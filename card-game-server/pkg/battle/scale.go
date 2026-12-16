package battle

import "slices"

// ScaleSkill converts an R one-star skill into the effective skill for this cast.
func ScaleSkill(base SkillSpec, rarity string, star int32) SkillSpec {
	steps := min(5, max(1, star)) - 1
	power := int64(10000 + 500*steps)
	prob := 200 * steps
	switch rarity {
	case "SR":
		power += 1500
		prob += 500
	case "SSR":
		power += 3500
		prob += 1000
	}
	base.Ratio = base.Ratio * power / 10000
	scaleBuff := func(b *BuffSpec) {
		if b.Type == Poison || b.Type == AtkUp {
			b.Value = b.Value * power / 10000
		}
		if (b.Type == Poison || b.Type == Stun) && b.Prob != 10000 {
			b.Prob = min(8000, b.Prob+prob)
		}
	}
	scaleBuff(&base.Buff)
	base.Effects = slices.Clone(base.Effects)
	for i := range base.Effects {
		e := &base.Effects[i]
		e.Ratio = e.Ratio * power / 10000
		if e.Kind == Buff {
			// The optional outer fields are shorthand for nested buff parameters.
			if e.Prob != 0 {
				e.Buff.Prob = e.Prob
			}
			if e.Duration != 0 {
				e.Buff.Duration = e.Duration
			}
			if e.Value != 0 {
				e.Buff.Value = e.Value
			}
			scaleBuff(&e.Buff)
			if e.Prob != 0 {
				e.Prob = e.Buff.Prob
			}
			if e.Value != 0 {
				e.Value = e.Buff.Value
			}
		} else {
			e.Value = e.Value * power / 10000
		}
	}
	return base
}
