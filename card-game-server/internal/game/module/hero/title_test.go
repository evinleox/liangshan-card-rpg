package hero

import (
	"testing"
	"time"

	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func TestEquipAndExpire(t *testing.T) {
	now := time.Date(2026, 12, 21, 0, 0, 0, 0, time.FixedZone("UTC+8", 8*3600))
	expires := now.AddDate(0, 0, 7)
	m := NewWithClock(nil, func() time.Time { return now })
	s := &repo.PlayerState{Titles: map[int32]repo.Title{1: {Name: "梁山第一猛将", ExpireAt: expires.Unix()}}}
	equip := func(id int32, want errcode.Code) {
		t.Helper()
		if _, code := m.equipTitle(s, &pb.EquipTitleReq{TitleId: id}); code != want {
			t.Fatal(id, code)
		}
	}
	check := func(want int32) {
		t.Helper()
		msg, _ := m.info(s, &pb.PlayerInfoReq{})
		p := msg.(*pb.PlayerInfoResp)
		if p.EquippedTitleId != want || len(p.Titles) != 1 || p.Titles[0].ExpireAt != expires.Unix() {
			t.Fatal(p)
		}
	}
	equip(1, 0)
	equip(2, errcode.ERR_TITLE_NOT_OWNED)
	check(1)
	equip(0, 0)
	check(0)
	equip(1, 0)
	now = expires.Add(-time.Nanosecond)
	check(1)
	now = expires
	check(0)
	equip(1, errcode.ERR_TITLE_EXPIRED)
}
