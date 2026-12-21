package chat

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

type Module struct {
	cfg     config.Source
	db      repo.Social
	push    repo.Push
	now     func() time.Time
	router  *router.Router
	mu      sync.Mutex
	seq     int64
	history [50]*pb.ChatMessage
}

func New(c config.Source, db repo.Social, now func() time.Time, push repo.Push) *Module {
	return &Module{cfg: c, db: db, push: push, now: now}
}
func (*Module) Name() string { return "chat" }
func (m *Module) Register(r *router.Router) {
	m.router = r
	router.BindQuery(r, pb.CmdID_CMD_CHAT_HISTORY_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_CHAT_SEND_REQ, m.send)
	router.BindQuery(r, pb.CmdID_CMD_REPLAY_GET_REQ, m.get)
	r.OnSuccess(m.hook)
}

func (m *Module) list(_ *repo.PlayerState, q *pb.ChatHistoryReq) (proto.Message, errcode.Code) {
	if q.Limit < 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	m.mu.Lock()
	defer m.mu.Unlock()
	n := min(int64(len(m.history)), m.seq)
	if q.Limit > 0 {
		n = min(n, int64(q.Limit))
	}
	out := new(pb.ChatHistoryResp)
	for i := m.seq - n; i < m.seq; i++ {
		out.Messages = append(out.Messages, proto.Clone(m.history[i%int64(len(m.history))]).(*pb.ChatMessage))
	}
	return out, 0
}
func (m *Module) publish(v *pb.ChatMessage) {
	m.mu.Lock()
	m.seq++
	v.MsgId = m.seq
	m.history[(m.seq-1)%int64(len(m.history))] = proto.Clone(v).(*pb.ChatMessage)
	m.mu.Unlock()
	if m.push != nil {
		data, err := proto.Marshal(&pb.ChatNotify{Message: v})
		if err == nil {
			m.push.Broadcast(pb.CmdID_CMD_CHAT_NOTIFY, data)
		}
	}
}
func validText(s string) bool { return utf8.ValidString(s) && utf8.RuneCountInString(s) <= 120 }
func (m *Module) System(content string) errcode.Code {
	if !m.router.Enabled(m.Name()) {
		return errcode.ERR_MODULE_DISABLED
	}
	if !validText(content) || strings.TrimSpace(content) == "" {
		return errcode.ERR_INVALID_ARGUMENT
	}
	m.publish(&pb.ChatMessage{Channel: "system", Content: content, SenderName: "聚义厅", SentAt: m.now().Unix()})
	return 0
}
func (m *Module) lookup(id string) (*pb.ReplayGetResp, errcode.Code) {
	if id == "" || len(id) > 64 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	v, err := m.db.Replay(context.Background(), id, m.now().Unix())
	if errors.Is(err, repo.ErrNotFound) {
		return nil, errcode.ERR_REPLAY_NOT_FOUND
	}
	if err != nil {
		return nil, errcode.ERR_INTERNAL
	}
	return v, 0
}
func (m *Module) get(_ *repo.PlayerState, q *pb.ReplayGetReq) (proto.Message, errcode.Code) {
	return m.lookup(q.ReplayId)
}
func name(s *repo.PlayerState) string {
	if s.Nickname != "" {
		return s.Nickname
	}
	return fmt.Sprintf("好汉%d", s.UID)
}
func (m *Module) send(s *repo.PlayerState, q *pb.ChatSendReq) (proto.Message, errcode.Code) {
	if !validText(q.Content) || strings.TrimSpace(q.Content) == "" && q.ReplayId == "" {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	now := m.now()
	if s.ChatSent && now.UnixMilli()-s.LastChatMS < (2*time.Second).Milliseconds() {
		return nil, errcode.ERR_CHAT_COOLDOWN
	}
	v := &pb.ChatMessage{Channel: "world", Content: strings.TrimSpace(q.Content), SenderUid: s.UID, SenderName: name(s), SenderTitleId: s.ActiveTitleID(now.Unix()), SentAt: now.Unix(), ReplayId: q.ReplayId}
	if f := s.Formations[pb.FormationType_FORMATION_PVE]; len(f.GetMembers()) > 0 {
		v.SenderAvatar = f.Members[0].HeroId
	}
	if q.ReplayId != "" {
		replay, code := m.lookup(q.ReplayId)
		if code != 0 {
			return nil, code
		}
		v.ReplaySummary = replay.Summary
	}
	s.ChatSent = true
	s.LastChatMS = now.UnixMilli()
	return &pb.ChatSendResp{Message: v}, 0
}

// Archive the actual resolved report, never re-simulate against hot tables.
func (m *Module) archive(kind string, report *pb.BattleReport) string {
	var key [16]byte
	if _, err := rand.Read(key[:]); err != nil {
		return ""
	}
	id := hex.EncodeToString(key[:])
	result := "败北"
	if report.AttackerWon {
		result = "获胜"
	} else if report.Timeout {
		result = "超时"
	}
	v := &pb.ReplayGetResp{ReplayId: id, Report: report, Summary: fmt.Sprintf("%s · %s · %d回合", kind, result, len(report.Rounds))}
	if m.db.SaveReplay(context.Background(), v, m.now().Unix()) != nil {
		return ""
	}
	return id
}
func (m *Module) hook(s *repo.PlayerState, id pb.CmdID, req, resp proto.Message) func(proto.Message) {
	// Battles remain shareable after chat reopens. Reads, sends and
	// announcements are gated independently of archival.
	sender := name(s)
	switch id {
	case pb.CmdID_CMD_CHAT_SEND_REQ:
		return func(v proto.Message) { m.publish(v.(*pb.ChatSendResp).Message) }
	case pb.CmdID_CMD_TOWER_CHALLENGE_REQ:
		return func(v proto.Message) {
			p := v.(*pb.TowerChallengeResp)
			p.ReplayId = m.archive("天罡演武塔", p.Report)
		}
	case pb.CmdID_CMD_PVE_CHALLENGE_REQ:
		return func(v proto.Message) { p := v.(*pb.PveChallengeResp); p.ReplayId = m.archive("主线", p.Report) }
	case pb.CmdID_CMD_CROSS_BOSS_CHALLENGE_REQ:
		return func(v proto.Message) {
			p := v.(*pb.CrossBossChallengeResp)
			p.ReplayId = m.archive("跨服讨伐", p.Report)
		}
	case pb.CmdID_CMD_ARENA_CHALLENGE_REQ:
		return func(v proto.Message) {
			p := v.(*pb.ArenaChallengeResp)
			p.ReplayId = m.archive("演武", p.Report)
			if p.Rank == 1 && p.Report.AttackerWon {
				m.System(sender + " 在演武场勇夺第一！")
			}
		}
	case pb.CmdID_CMD_GACHA_DRAW_REQ:
		pool, _ := m.cfg.Current().Pool(req.(*pb.GachaDrawReq).PoolId)
		for _, item := range resp.(*pb.GachaDrawResp).Drops {
			for _, d := range pool.Drops {
				if d.PityTarget && item.ItemId == d.FragmentID && item.Count == int64(d.Count) {
					return func(proto.Message) { m.System(sender + " 在" + pool.Name + "抽中保底大奖！") }
				}
			}
		}
	}
	return nil
}
