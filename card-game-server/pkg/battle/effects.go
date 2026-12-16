package battle

import "maps"

const (
	Damage    = "DAMAGE"
	Heal      = "HEAL"
	Shield    = "SHIELD"
	Lifesteal = "LIFESTEAL"
	Cleanse   = "CLEANSE"
	AddRage   = "ADD_RAGE"
	Buff      = "BUFF"
)

// EffectSpec is a value snapshot. Ratios and probabilities are basis points.
// A zero probability means unconditional for non-buff effects.
type EffectSpec struct {
	Kind, Target   string
	Ratio, Value   int64
	Prob, Duration int32
	Buff           BuffSpec
}

// EffectHandler acts once per live target. Handlers must be deterministic,
// access only the supplied context and spec, and never retain the context.
type EffectHandler func(EffectContext, EffectSpec)
type EffectRegistry struct{ handlers map[string]EffectHandler }

func NewEffectRegistry() EffectRegistry {
	return EffectRegistry{map[string]EffectHandler{
		Damage:    func(c EffectContext, e EffectSpec) { c.Damage(damage(c.Attack(), c.target.DEF, e.Ratio)) },
		Heal:      func(c EffectContext, e EffectSpec) { c.Heal(c.Attack() * e.Ratio / 10000) },
		Shield:    func(c EffectContext, e EffectSpec) { c.Shield(e.Value+c.Attack()*e.Ratio/10000, e.Duration) },
		Lifesteal: func(c EffectContext, e EffectSpec) { c.Heal(c.CastDamage() * e.Ratio / 10000) },
		Cleanse:   func(c EffectContext, e EffectSpec) { c.Cleanse(e.Value) },
		AddRage:   func(c EffectContext, e EffectSpec) { c.AddRage(e.Value) },
		Buff:      func(c EffectContext, e EffectSpec) { c.ApplyBuff(e.Buff) },
	}}
}

// RegisterEffect returns a new registry. Neither the built-ins nor other
// concurrent simulations are changed by an override.
func RegisterEffect(kind string, h EffectHandler) EffectRegistry {
	return NewEffectRegistry().RegisterEffect(kind, h)
}
func (r EffectRegistry) RegisterEffect(kind string, h EffectHandler) EffectRegistry {
	if kind == "" || h == nil {
		panic("invalid effect registration")
	}
	if r.handlers == nil {
		r = NewEffectRegistry()
	}
	r.handlers = maps.Clone(r.handlers)
	r.handlers[kind] = h
	return r
}

type shield struct {
	remaining int64
	expires   int // inclusive end round, zero means until depleted
}
type castState struct {
	actor  *unit
	event  *ActionEvent
	round  int
	damage int64
}
type EffectContext struct {
	cast   *castState
	target *unit
}

func (c EffectContext) Attack() int64               { return c.cast.actor.attack() }
func (c EffectContext) CastDamage() int64           { return c.cast.damage }
func (c EffectContext) TargetHP() (hp, maxHP int64) { return c.target.HP, c.target.maxHP }
func (c EffectContext) log(e EffectLog)             { c.cast.event.Effects = append(c.cast.event.Effects, e) }
func (c EffectContext) Damage(amount int64) {
	if c.target.HP <= 0 {
		return
	}
	hit := c.target.hit(amount)
	c.cast.damage += hit.Amount
	c.log(hit)
	if c.target.HP == 0 {
		c.log(c.target.effect("DEATH", 0))
	}
}
func (c EffectContext) Heal(amount int64) {
	v := c.target
	if v.HP <= 0 {
		return
	}
	amount = min(v.maxHP-v.HP, max(int64(0), amount))
	v.HP += amount
	c.log(v.effect(Heal, amount))
}
func (c EffectContext) Shield(amount int64, duration int32) {
	if amount <= 0 {
		return
	}
	layer := shield{remaining: amount}
	if duration > 0 {
		layer.expires = c.cast.round + int(duration) - 1
	}
	c.target.shields = append(c.target.shields, layer)
	log := c.target.effect(Shield, amount)
	log.Duration = duration
	c.log(log)
}
func (c EffectContext) Cleanse(n int64) {
	v := c.target
	keep := v.buffs[:0]
	for _, b := range v.buffs {
		if n > 0 && (b.Type == Stun || b.Type == Poison) {
			e := v.effect("BUFF_REMOVE", 0)
			e.Buff = b.Type
			c.log(e)
			n--
		} else {
			keep = append(keep, b)
		}
	}
	v.buffs = keep
}
func (c EffectContext) AddRage(delta int64) {
	v := c.target
	before := v.Rage
	v.Rage = int32(min(int64(100), max(int64(0), int64(before)+delta)))
	c.log(v.effect("RAGE", int64(v.Rage-before)))
}
func (c EffectContext) ApplyBuff(b BuffSpec) {
	c.log(c.target.apply(b, c.cast.actor.ref, c.Attack(), c.cast.round))
}

func (f *fight) execute(c EffectContext, e EffectSpec) {
	handler := f.registry.handlers[e.Kind]
	if handler == nil || c.target.HP <= 0 {
		return
	}
	if e.Kind == Buff {
		// Legacy guaranteed buffs also advance the local random stream.
		if f.rng.Int31n(10000) >= e.Buff.Prob {
			return
		}
	} else if e.Prob > 0 && e.Prob < 10000 && f.rng.Int31n(10000) >= e.Prob {
		return
	}
	handler(c, e)
}

func legacyEffects(s SkillSpec) []EffectSpec {
	var effects []EffectSpec
	if s.Target != AllyAll && s.Target != Self {
		effects = append(effects, EffectSpec{Kind: Damage, Target: s.Target, Ratio: s.Ratio})
	}
	if s.Buff.Type != "" {
		effects = append(effects, EffectSpec{Kind: Buff, Target: s.Target, Buff: s.Buff})
	}
	return effects
}

func (f *fight) cast(actor *unit, s SkillSpec, event *ActionEvent) {
	state := castState{actor: actor, event: event, round: f.round.Round}
	if len(s.Effects) == 0 {
		// Old reports interleave damage and status per target, including AoE.
		effects := legacyEffects(s)
		for _, v := range f.targets(actor, s.Target) {
			for _, e := range effects {
				f.execute(EffectContext{&state, v}, e)
			}
		}
		return
	}
	// Lock each selector for this cast. A lethal hit must not transfer a
	// follow-up stun to a different frontliner. Never iterate the map.
	targets := make(map[string][]*unit)
	for _, e := range s.Effects {
		if e.Kind == Lifesteal {
			e.Target = Self
		}
		if e.Target == "" {
			e.Target = s.Target
		}
		if _, ok := targets[e.Target]; !ok {
			targets[e.Target] = f.targets(actor, e.Target)
		}
		for _, v := range targets[e.Target] {
			f.execute(EffectContext{&state, v}, e)
		}
	}
}
