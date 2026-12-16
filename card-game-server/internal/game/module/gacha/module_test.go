package gacha

import (
	"errors"
	"testing"

	"card-game-server/internal/game/attr"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
)

func TestPityAndAtomicity(t *testing.T) {
	c, err := config.Load("../../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	m := New(c)
	m.roll = func(n int64) (int64, error) { return 0, nil }
	s := attr.NewPlayer(1, c)
	s.Diamond = 13500
	s.Pity[2] = 7
	s.Pending = nil
	q := &pb.GachaDrawReq{PoolId: 1, Count: 10}
	for batch := 1; batch <= 5; batch++ {
		msg, code := m.draw(s, q)
		if code != errcode.OK {
			t.Fatal(code)
		}
		resp := msg.(*pb.GachaDrawResp)
		if resp.PityCount != int32(batch*10%50) || len(resp.Drops) != 10 {
			t.Fatal(resp)
		}
		for i, d := range resp.Drops {
			want := int64(5)
			if batch == 5 && i == 9 {
				want = 30
			}
			if d.Count != want {
				t.Fatal(batch, i, d)
			}
		}
	}
	if s.Diamond != 0 || s.Items[201001] != 275 || s.Pity[2] != 7 || len(s.Pending) != 60 {
		t.Fatal(s)
	}
	if _, code := m.draw(s, q); code != errcode.ERR_CURRENCY_NOT_ENOUGH || len(s.Pending) != 60 {
		t.Fatal(code)
	}
	s.Diamond = 3000
	n := 0
	m.roll = func(total int64) (int64, error) {
		n++
		if n == 9 {
			return 0, errors.New("rng failure")
		}
		return 0, nil
	}
	if _, code := m.draw(s, q); code != errcode.ERR_INTERNAL || s.Diamond != 3000 || s.Pity[1] != 0 || s.Items[201001] != 275 || len(s.Pending) != 60 {
		t.Fatal("partial commit")
	}
	s.Pity[1] = 11
	m.roll = func(n int64) (int64, error) { return n - 1, nil }
	q.Count = 1
	if _, code := m.draw(s, q); code != errcode.OK || s.Pity[1] != 0 || s.Diamond != 2700 {
		t.Fatal("natural pity reset")
	}
}
func TestWeaponPity(t *testing.T) {
	c, err := config.Load("../../../../configs")
	if err != nil {
		t.Fatal(err)
	}
	m := New(c)
	m.roll = func(int64) (int64, error) { return 0, nil }
	s := attr.NewPlayer(1, c)
	s.Pity[1] = 12
	s.Pity[2] = 40
	msg, code := m.draw(s, &pb.GachaDrawReq{PoolId: 2, Count: 10})
	if code != 0 || msg.(*pb.GachaDrawResp).Drops[9].Count != 30 || s.Pity[1] != 12 || s.Pity[2] != 0 || s.Items[301001] != 75 {
		t.Fatal(msg, code)
	}
}
