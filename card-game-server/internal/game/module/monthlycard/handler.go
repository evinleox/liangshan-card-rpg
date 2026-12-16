package monthlycard

import (
	"card-game-server/internal/game/reward"
	"card-game-server/internal/repo"
	"fmt"
	"time"

	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

func card(s *repo.PlayerState, id int32, now time.Time) *pb.MonthlyCard {
	v := s.Cards[id]
	return &pb.MonthlyCard{CardId: id, ExpireAt: v.Expires, ClaimedToday: v.ClaimDay == reward.Day(now)}
}
func (m *Module) info(s *repo.PlayerState, _ *pb.MonthlyCardInfoReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	now := m.now()
	out := &pb.MonthlyCardInfoResp{}
	for _, id := range cfg.CardIDs() {
		out.Cards = append(out.Cards, card(s, id, now))
	}
	return out, errcode.OK
}

// Activate simulates a successful payment in the MVP.
func (m *Module) activate(s *repo.PlayerState, q *pb.MonthlyCardActivateReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	c, ok := cfg.Card(q.CardId)
	if !ok {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	now := m.now()
	v := s.Cards[c.ID]
	v.Expires = max(now.Unix(), v.Expires) + c.Days*86400
	s.Record("monthlycard.activate", fmt.Sprintf("card:%d:expires", c.ID), c.Days*86400, v.Expires)
	s.Cards[c.ID] = v
	s.Diamond += c.Instant
	s.Record("monthlycard.activate", "diamond", c.Instant, s.Diamond)
	return &pb.MonthlyCardActivateResp{Card: card(s, c.ID, now), Diamond: s.Diamond}, errcode.OK
}
func (m *Module) claim(s *repo.PlayerState, q *pb.MonthlyCardClaimReq) (proto.Message, errcode.Code) {
	cfg := m.cfg.Current()
	c, ok := cfg.Card(q.CardId)
	if !ok {
		return nil, errcode.ERR_CONFIG_NOT_FOUND
	}
	now := m.now()
	v := s.Cards[c.ID]
	if v.Expires <= now.Unix() {
		return nil, errcode.ERR_CARD_INACTIVE
	}
	if v.ClaimDay == reward.Day(now) {
		return nil, errcode.ERR_ALREADY_CLAIMED
	}
	v.ClaimDay = reward.Day(now)
	s.Cards[c.ID] = v
	s.Diamond += c.Daily
	s.Record("monthlycard.claim", "diamond", c.Daily, s.Diamond)
	return &pb.MonthlyCardClaimResp{Card: card(s, c.ID, now), Diamond: s.Diamond}, errcode.OK
}
