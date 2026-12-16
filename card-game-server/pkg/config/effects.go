package config

func enemyTarget(t string) bool {
	return t == "TARGET_FRONT_SINGLE" || t == "TARGET_LOWEST_HP" || t == "TARGET_ENEMY_ALL"
}
func friendlyTarget(t string) bool { return t == "TARGET_SELF" || t == "TARGET_ALLY_ALL" }

func (e Effect) valid() bool {
	enemy, friendly := enemyTarget(e.Target), friendlyTarget(e.Target)
	if e.Prob < 0 || e.Prob > 10000 || e.Duration < 0 {
		return false
	}
	if e.Kind == "BUFF" {
		b := e.Buff
		if b == nil || e.Ratio != 0 || e.Value != 0 || e.Duration != 0 || e.Prob != 0 || b.Prob <= 0 || b.Prob > 10000 || b.Duration <= 0 {
			return false
		}
		return friendly && b.Type == "ATK_UP" && b.Value > 0 || enemy && (b.Type == "POISON" && b.Value > 0 || b.Type == "STUN" && b.Value == 0)
	}
	if e.Buff != nil || e.Duration != 0 && e.Kind != "SHIELD" {
		return false
	}
	switch e.Kind {
	case "DAMAGE":
		return enemy && e.Ratio > 0 && e.Value == 0
	case "HEAL":
		return friendly && e.Ratio > 0 && e.Value == 0
	case "LIFESTEAL":
		return (e.Target == "TARGET_SELF" || e.Target == "") && e.Ratio > 0 && e.Value == 0
	case "SHIELD":
		return friendly && (e.Ratio > 0 && e.Value == 0 || e.Value > 0 && e.Ratio == 0)
	case "CLEANSE":
		return friendly && e.Value > 0 && e.Ratio == 0
	case "ADD_RAGE":
		return (friendly || enemy) && e.Value != 0 && e.Ratio == 0
	}
	return false
}
