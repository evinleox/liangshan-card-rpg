package battle

import (
	"math/rand"
	"slices"
	"sort"
)

type status struct {
	BuffSpec
	source UnitRef
	// First round in which this status can consume a turn.
	first int
}
type unit struct {
	next int
	UnitSnap
	ref     UnitRef
	acted   bool
	buffs   []status
	maxHP   int64
	shields []shield
}

type fight struct {
	registry EffectRegistry
	rng      *rand.Rand
	units    []*unit // Attackers first, then defenders, each in position order.
	round    RoundLog
}

func (f *fight) add(team []UnitSnap, attacker bool) {
	for _, snap := range team {
		snap.Rage = min(100, max(0, snap.Rage))
		f.units = append(f.units, &unit{UnitSnap: snap, maxHP: snap.HP, ref: UnitRef{attacker, snap.Pos}})
	}
}

func before(a, b *unit) bool {
	if a.ref.Attacker != b.ref.Attacker {
		return a.ref.Attacker
	}
	return a.Pos < b.Pos
}

// Run expects validated snapshots with positive stats and unique positions per side.
// Both runtime state and the returned report own their data.
func Run(in BattleInput) BattleReport { return NewEffectRegistry().Run(in) }

func (reg EffectRegistry) Run(in BattleInput) BattleReport {
	if reg.handlers == nil {
		reg = NewEffectRegistry()
	}
	r := BattleReport{Seed: in.Seed, Attackers: slices.Clone(in.Attackers), Defenders: slices.Clone(in.Defenders)}
	for _, team := range [][]UnitSnap{r.Attackers, r.Defenders} {
		for i := range team {
			v := &team[i]
			v.StartBuffs = slices.Clone(v.StartBuffs)
			v.Normal.Effects = slices.Clone(v.Normal.Effects)
			v.Ultimate.Effects = slices.Clone(v.Ultimate.Effects)
			for j := range v.Normals {
				v.Normals[j].Effects = slices.Clone(v.Normals[j].Effects)
			}
		}
	}
	f := fight{registry: reg, rng: rand.New(rand.NewSource(in.Seed))}
	f.add(in.Attackers, true)
	f.add(in.Defenders, false)
	sort.Slice(f.units, func(i, j int) bool { return before(f.units[i], f.units[j]) })
	// No current effect changes speed, so the order is invariant across rounds.
	order := slices.Clone(f.units)
	sort.Slice(order, func(i, j int) bool {
		a, b := order[i], order[j]
		if a.SPD != b.SPD {
			return a.SPD > b.SPD
		}
		return before(a, b)
	})
	for n := 1; n <= MaxRounds; n++ {
		f.round = RoundLog{Round: n}
		if n == 1 {
			for _, u := range f.units {
				for _, b := range u.StartBuffs {
					if b.Type == AtkUp && b.Duration > 0 {
						u.buffs = append(u.buffs, status{b, u.ref, 1})
						e := u.effect("BUFF_APPLY", b.Value)
						e.Buff = b.Type
						e.Duration = b.Duration
						f.round.Events = append(f.round.Events, ActionEvent{Actor: u.ref, Kind: "START_BUFF", Effects: []EffectLog{e}})
					}
				}
			}
		}
		f.start()
		done, won := f.result()
		if !done {
			for _, u := range order {
				if u.HP <= 0 {
					continue
				}
				f.act(u)
				u.acted = true
				done, won = f.result()
				if done {
					break
				}
			}
		}
		if !done {
			f.expire()
		}
		for _, event := range f.round.Events {
			if event.Actor.Attacker {
				for _, effect := range event.Effects {
					if !effect.Target.Attacker && effect.Kind == "DAMAGE" {
						r.TotalDamage += effect.Amount
					}
				}
			}
		}
		r.Rounds = append(r.Rounds, f.round)
		if done {
			r.AttackerWon = won
			return r
		}
	}
	r.Timeout = true
	return r
}

func (f *fight) result() (done, won bool) {
	var a, d bool
	for _, u := range f.units {
		if u.HP <= 0 {
			continue
		}
		if u.ref.Attacker {
			a = true
		} else {
			d = true
		}
	}
	return !a || !d, a && !d
}

func (f *fight) targets(actor *unit, target string) []*unit {
	if target == Self {
		return []*unit{actor}
	}
	var list []*unit
	for _, u := range f.units {
		if u.HP <= 0 || (actor.ref.Attacker == u.ref.Attacker) != (target == AllyAll) {
			continue
		}
		switch target {
		case FrontSingle:
			return []*unit{u}
		case LowestHP:
			if len(list) == 0 {
				list = append(list, u)
			} else if u.HP < list[0].HP {
				list[0] = u
			}
		case AllyAll, EnemyAll:
			list = append(list, u)
		}
	}
	return list
}

func (u *unit) effect(kind string, amount int64) EffectLog {
	return EffectLog{Target: u.ref, Kind: kind, Amount: amount, HPAfter: u.HP, RageAfter: u.Rage}
}

func (u *unit) hit(amount int64) EffectLog {
	amount = max(int64(1), amount)
	for amount > 0 && len(u.shields) > 0 {
		layer := &u.shields[0]
		absorbed := min(amount, layer.remaining)
		amount -= absorbed
		layer.remaining -= absorbed
		if layer.remaining == 0 {
			u.shields = u.shields[1:]
		}
	}
	amount = min(amount, u.HP)
	u.HP -= amount
	u.Rage = min(100, u.Rage+25)
	return u.effect("DAMAGE", amount)
}

func (u *unit) find(kind string) int {
	for i, b := range u.buffs {
		if b.Type == kind {
			return i
		}
	}
	return -1
}
func (u *unit) attack() int64 {
	scale := int64(10000)
	for _, b := range u.buffs {
		if b.Type == AtkUp {
			scale += b.Value
		}
	}
	return u.ATK * scale / 10000
}

func damage(atk, def, ratio int64) int64 {
	mitigation := atk * 1000 / max(int64(1), atk+2*def)
	return max(int64(1), atk*ratio*mitigation/10000000)
}

func (f *fight) act(u *unit) {
	e := ActionEvent{Actor: u.ref}
	if u.find(Stun) >= 0 {
		e.Kind = "SKIP_STUNNED"
		f.round.Events = append(f.round.Events, e)
		return
	}
	skill := u.Normal
	e.Kind = "NORMAL"
	if u.Rage >= 100 {
		skill = u.Ultimate
		e.Kind = "ULTIMATE"
		u.Rage = 0
	} else {
		if u.Normals[0].ID != 0 {
			skill = u.Normals[u.next]
			u.next = (u.next + 1) % len(u.Normals)
		}
		u.Rage = min(100, u.Rage+50)
	}
	skill = ScaleSkill(skill, u.Rarity, u.Star)
	e.SkillID = skill.ID
	e.Effects = append(e.Effects, u.effect("RAGE", int64(u.Rage)))
	f.cast(u, skill, &e)
	f.round.Events = append(f.round.Events, e)
}

// A new application replaces the same status. Poison snapshots effective ATK.
func (u *unit) apply(b BuffSpec, source UnitRef, atk int64, round int) EffectLog {
	if b.Type == Poison {
		b.Value = max(int64(1), atk*b.Value/10000)
		round++
	} else if b.Type == Stun && u.acted {
		round++
	}
	s := status{b, source, round}
	if i := u.find(b.Type); i >= 0 {
		u.buffs[i] = s
	} else {
		u.buffs = append(u.buffs, s)
	}
	e := u.effect("BUFF_APPLY", b.Value)
	e.Buff = b.Type
	e.Duration = b.Duration
	return e
}

func (f *fight) start() {
	for _, u := range f.units {
		u.acted = false
		i := u.find(Poison)
		if u.HP <= 0 || i < 0 {
			continue
		}
		b := u.buffs[i]
		hit := u.hit(b.Value)
		hit.Buff = Poison
		e := ActionEvent{Actor: b.source, Kind: "POISON", Effects: []EffectLog{hit}}
		if u.HP == 0 {
			e.Effects = append(e.Effects, u.effect("DEATH", 0))
		}
		f.round.Events = append(f.round.Events, e)
	}
}
func (f *fight) expire() {
	for _, u := range f.units {
		if u.HP <= 0 {
			continue
		}
		u.shields = slices.DeleteFunc(u.shields, func(v shield) bool { return v.expires > 0 && v.expires <= f.round.Round })
		kept := u.buffs[:0]
		for _, b := range u.buffs {
			if b.first <= f.round.Round {
				b.Duration--
			}
			if b.Duration > 0 {
				kept = append(kept, b)
				continue
			}
			effect := u.effect("BUFF_REMOVE", 0)
			effect.Buff = b.Type
			f.round.Events = append(f.round.Events, ActionEvent{Actor: u.ref, Kind: "BUFF_REMOVE", Effects: []EffectLog{effect}})
		}
		u.buffs = kept
	}
}
