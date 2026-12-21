package attr

import (
	"fmt"

	"card-game-server/internal/repo"
	"card-game-server/pkg/battle"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func NewHero(h config.Hero) *pb.Hero {
	return &pb.Hero{HeroId: h.ID, Level: 1, Star: 1, Rarity: h.Rarity, EquipUids: make([]int64, config.SlotCount)}
}

func NewPlayer(uid int64, c *config.Config) *repo.PlayerState {
	g := c.Growth()
	s := &repo.PlayerState{
		Purchases: map[int32]repo.Purchase{}, Cards: map[int32]repo.Subscription{},
		UID: uid, Diamond: g.Diamond, Gold: g.Gold, MaxStageID: 1,
		Heroes: map[int32]*pb.Hero{}, Items: map[int32]int64{}, Equips: map[int64]*pb.Equip{},
		Formations: map[pb.FormationType]*pb.Formation{}, Pity: map[int32]int32{},
	}
	s.WelcomePending = true
	s.Record("starter", "diamond", s.Diamond, s.Diamond)
	s.Record("starter", "gold", s.Gold, s.Gold)
	for i, id := range c.Starters() {
		h, _ := c.Hero(id)
		v := NewHero(h)
		weapon, _ := c.Weapon(id)
		e := GrantEquip(s, weapon, "starter")
		e.OwnerHeroId = id
		v.EquipUids[0] = e.EquipUid
		RecalcAttr(v, s.Equips, c)
		s.Heroes[id] = v
		s.Record("starter", fmt.Sprintf("hero:%d", id), 1, 1)
		for _, kind := range []pb.FormationType{pb.FormationType_FORMATION_PVE, pb.FormationType_FORMATION_PVP_DEF} {
			f := s.Formations[kind]
			if f == nil {
				f = &pb.Formation{Type: kind}
				s.Formations[kind] = f
			}
			f.Members = append(f.Members, &pb.Position{Pos: int32(i + 1), HeroId: id})
		}
	}
	return s
}

func stats(a config.Attr) *pb.Attr {
	return &pb.Attr{Hp: int64(a.HP), Atk: int64(a.ATK), Def: int64(a.DEF), Spd: int64(a.SPD)}
}

func NewEquip(uid int64, e config.Equip) *pb.Equip {
	v := &pb.Equip{EquipUid: uid, CfgId: e.ID, Slot: e.Slot, Flat: stats(e.Flat), Pct: stats(e.Pct), SetId: e.SetID, ExclusiveHeroId: e.ExclusiveHeroID}
	for _, a := range e.Affixes {
		v.Affixes = append(v.Affixes, Affix(a))
	}
	return v
}

func GrantEquip(s *repo.PlayerState, e config.Equip, reason string) *pb.Equip {
	s.LastEquipUID++
	for s.Equips[s.LastEquipUID] != nil {
		s.LastEquipUID++
	}
	v := NewEquip(s.LastEquipUID, e)
	s.Equips[v.EquipUid] = v
	s.Record(reason, fmt.Sprintf("equip:%d:%d", v.CfgId, v.EquipUid), 1, 1)
	return v
}

// Walk slots in order so that simultaneous set effects have stable replay order.
func bonuses(h *pb.Hero, equips map[int64]*pb.Equip, c *config.Config) []config.Bonus {
	var active []config.Bonus
	counts := map[int32]int{}
	for slot, id := range h.EquipUids {
		e := equips[id]
		if id == 0 || e == nil || e.SetId == 0 || e.OwnerHeroId != h.HeroId || int(e.Slot) != slot {
			continue
		}
		counts[e.SetId]++
		set, _ := c.Set(e.SetId)
		for _, b := range set.Bonuses {
			if b.Pieces == counts[e.SetId] {
				active = append(active, b)
			}
		}
	}
	return active
}

func RecalcAttr(h *pb.Hero, equips map[int64]*pb.Equip, c *config.Config) {
	base, _ := c.Hero(h.HeroId)
	tier, _ := c.Rarity(h.Rarity)
	star := 10000 + int64(h.Star-1)*c.Growth().StarBonus
	active := bonuses(h, equips, c)
	calc := func(raw int32, get func(*pb.Attr) int64) int64 {
		v := int64(raw) * int64(tier.Scale) * star / 100000000
		pct := int64(10000)
		for slot, id := range h.EquipUids {
			if e := equips[id]; id != 0 && e != nil && e.OwnerHeroId == h.HeroId && int(e.Slot) == slot {
				v += get(e.Flat)
				pct += get(e.Pct)
				for _, a := range e.Affixes {
					v += get(a.Flat)
					pct += get(a.Pct)
				}
			}
		}
		for _, b := range active {
			v += get(stats(b.Flat))
			pct += get(stats(b.Pct))
		}
		return v * pct / 10000
	}
	a := base.Base
	h.Attr = &pb.Attr{
		Hp: calc(a.HP, (*pb.Attr).GetHp), Atk: calc(a.ATK, (*pb.Attr).GetAtk),
		Def: calc(a.DEF, (*pb.Attr).GetDef), Spd: calc(a.SPD, (*pb.Attr).GetSpd),
	}
	h.Power = Power(h.Attr)
}

func Snapshot(s *repo.PlayerState, c *config.Config, kind pb.FormationType) *pb.FormationSnap {
	snap := &pb.FormationSnap{}
	for _, p := range s.Formations[kind].GetMembers() {
		h := s.Heroes[p.HeroId]
		spec, _ := c.Hero(p.HeroId)
		u := &pb.UnitSnap{
			Pos: p.Pos, HeroId: p.HeroId, Attr: proto.Clone(h.Attr).(*pb.Attr),
			NormalSkillId: spec.NormalSkillIDs[0], NormalSkillIds: spec.NormalSkillIDs,
			UltimateSkillId: spec.UltimateSkillID, Rarity: h.Rarity, Star: h.Star,
		}
		for _, b := range bonuses(h, s.Equips, c) {
			u.Rage = min(100, u.Rage+b.Rage)
			if b.Buff.Type != "" {
				u.StartBuffs = append(u.StartBuffs, &pb.StartBuff{Type: b.Buff.Type, Value: int64(b.Buff.Value), Duration: b.Buff.Duration})
			}
		}
		snap.Units = append(snap.Units, u)
	}
	ApplyBonds(snap, c)
	return snap
}

func Defense(s *repo.PlayerState, c *config.Config) *pb.PvpSnapshot {
	d := Snapshot(s, c, pb.FormationType_FORMATION_PVP_DEF)
	entry := &pb.RankEntry{Uid: s.UID, Nickname: s.Nickname, Score: s.Score}
	for _, u := range d.Units {
		entry.Power += Power(u.Attr)
	}
	return &pb.PvpSnapshot{Player: entry, Defense: d}
}

// BattleUnit keeps skills at base values. Run scales them exactly once per cast.
func BattleUnit(u *pb.UnitSnap, c *config.Config) battle.UnitSnap {
	buff := func(b *config.Buff) battle.BuffSpec {
		if b == nil {
			return battle.BuffSpec{}
		}
		return battle.BuffSpec{Type: b.Type, Duration: b.Duration, Prob: b.Prob, Value: int64(b.Value)}
	}
	skill := func(id int32) battle.SkillSpec {
		s, _ := c.Skill(id)
		v := battle.SkillSpec{ID: id, Target: s.Target, Ratio: int64(s.Ratio)}
		v.Buff = buff(s.Buff)
		for _, e := range s.Effects {
			v.Effects = append(v.Effects, battle.EffectSpec{Kind: e.Kind, Target: e.Target, Ratio: int64(e.Ratio), Value: int64(e.Value), Prob: e.Prob, Duration: e.Duration, Buff: buff(e.Buff)})
		}
		return v
	}
	a := u.Attr
	v := battle.UnitSnap{
		HeroID: u.HeroId, Pos: u.Pos, HP: a.Hp, ATK: a.Atk, DEF: a.Def, SPD: a.Spd,
		Rage: u.Rage, Rarity: u.Rarity, Star: u.Star, Ultimate: skill(u.UltimateSkillId),
	}
	for _, b := range u.StartBuffs {
		v.StartBuffs = append(v.StartBuffs, battle.BuffSpec{Type: b.Type, Value: b.Value, Duration: b.Duration, Prob: 10000})
	}
	ids := u.NormalSkillIds
	if len(ids) != len(v.Normals) {
		// Older snapshots used a single skill ID from the retired skill table.
		if h, ok := c.Hero(u.HeroId); ok {
			ids = h.NormalSkillIDs
			v.Ultimate = skill(h.UltimateSkillID)
		} else {
			v.Normal = skill(u.NormalSkillId)
			return v
		}
	}
	for i, id := range ids {
		v.Normals[i] = skill(id)
	}
	return v
}

// Refresh rehydrates template-derived stats without changing ownership or progression.
func Refresh(s *repo.PlayerState, c *config.Config) {
	for uid, e := range s.Equips {
		spec, ok := c.Equip(e.CfgId)
		if !ok {
			continue
		}
		v := NewEquip(uid, spec)
		v.Level = e.Level
		ApplyLevel(v, spec, c.Growth())
		if len(e.Affixes) == len(v.Affixes) {
			v.Affixes = e.Affixes
		}
		v.OwnerHeroId = e.OwnerHeroId
		s.Equips[uid] = v
	}
	for _, h := range s.Heroes {
		RecalcAttr(h, s.Equips, c)
	}
}

func Power(a *pb.Attr) int64 { return a.Hp + 10*a.Atk + 8*a.Def + 5*a.Spd }

// ApplyLevel always starts from the template to avoid compounded rounding.
func ApplyLevel(e *pb.Equip, spec config.Equip, g config.Growth) {
	e.Flat, e.Pct = stats(spec.Flat), stats(spec.Pct)
	for _, a := range []*pb.Attr{e.Flat, e.Pct} {
		factor := 10000 + int64(e.Level)*g.EnhancePct
		a.Hp = a.Hp * factor / 10000
		a.Atk = a.Atk * factor / 10000
		a.Def = a.Def * factor / 10000
		a.Spd = a.Spd * factor / 10000
	}
}

func Affix(a config.Affix) *pb.Affix { return &pb.Affix{Flat: stats(a.Flat), Pct: stats(a.Pct)} }
