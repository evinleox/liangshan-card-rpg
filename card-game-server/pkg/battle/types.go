// Package battle simulates fights using only the supplied value snapshots.
package battle

const (
	MaxRounds   = 20
	FrontSingle = "TARGET_FRONT_SINGLE"
	LowestHP    = "TARGET_LOWEST_HP"
	EnemyAll    = "TARGET_ENEMY_ALL"
	AllyAll     = "TARGET_ALLY_ALL"
	Self        = "TARGET_SELF"
	Stun        = "STUN"
	Poison      = "POISON"
	AtkUp       = "ATK_UP"
)

type BattleInput struct {
	Seed                 int64
	Attackers, Defenders []UnitSnap
}
type UnitSnap struct {
	StartBuffs        []BuffSpec
	Pos, HeroID       int32
	HP, ATK, DEF, SPD int64
	Rage              int32
	Normal, Ultimate  SkillSpec // Normal is the fallback for legacy single-skill snapshots.
	Normals           [3]SkillSpec
	Rarity            string
	Star              int32
}
type SkillSpec struct {
	ID      int32
	Target  string
	Ratio   int64
	Buff    BuffSpec     // Empty type means no buff.
	Effects []EffectSpec `json:",omitempty"`
}
type BuffSpec struct {
	Type           string
	Prob, Duration int32
	Value          int64
}
type BattleReport struct {
	TotalDamage          int64
	Seed                 int64
	Attackers, Defenders []UnitSnap
	Rounds               []RoundLog
	AttackerWon, Timeout bool
}
type RoundLog struct {
	Round  int
	Events []ActionEvent
}
type UnitRef struct {
	Attacker bool
	Pos      int32
}
type ActionEvent struct {
	Actor   UnitRef
	Kind    string
	SkillID int32
	Effects []EffectLog
}
type EffectLog struct {
	Target          UnitRef
	Kind            string
	Amount, HPAfter int64
	RageAfter       int32
	Buff            string
	Duration        int32
}
