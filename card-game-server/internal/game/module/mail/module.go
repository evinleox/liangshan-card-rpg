package mail

import (
	"cmp"
	"context"
	"fmt"
	"math"
	"slices"
	"strings"
	"time"
	"unicode/utf8"

	"card-game-server/internal/game/reward"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/pkg/config"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
)

type Module struct {
	cfg    config.Source
	db     repo.Social
	now    func() time.Time
	push   repo.Push
	router *router.Router
}

func New(c config.Source, db repo.Social, now func() time.Time, push repo.Push) *Module {
	return &Module{cfg: c, db: db, now: now, push: push}
}
func (*Module) Name() string { return "mail" }
func (m *Module) Register(r *router.Router) {
	m.router = r
	router.Bind(r, pb.CmdID_CMD_MAIL_LIST_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_MAIL_CLAIM_REQ, m.claim)
	router.Bind(r, pb.CmdID_CMD_MAIL_DELETE_REQ, m.remove)
	r.OnSuccess(func(s *repo.PlayerState, id pb.CmdID, _, _ proto.Message) func(proto.Message) {
		if id == pb.CmdID_CMD_AUTH_REQ && r.Enabled(m.Name()) {
			m.prepare(s)
		}
		return nil
	})
	r.OnReady(func(uid int64) { m.notify(uid, 0) })
}
func (m *Module) prepare(s *repo.PlayerState) {
	now := m.now().Unix()
	if s.Mail == nil {
		s.Mail = map[int64]repo.MailFlags{}
	}
	for id, v := range s.Mail {
		if v.Expires <= now {
			delete(s.Mail, id)
		}
	}
	if !s.WelcomePending {
		return
	}
	s.WelcomePending = false
	s.Welcome = &pb.MailItem{MailId: 1, Title: "梁山聚义迎新礼", Sender: "聚义厅", Content: "好汉远道而来，请收下这份见面礼。", CreatedAt: now, ExpireAt: now + repo.RetentionSeconds}
	for _, v := range m.cfg.Current().Daily().Welcome {
		s.Welcome.Attachments = append(s.Welcome.Attachments, reward.Item(v))
	}
}

func (m *Module) inbox(s *repo.PlayerState) (*pb.MailListResp, errcode.Code) {
	now := m.now().Unix()
	items, err := m.db.Inbox(context.Background(), s.UID, now)
	if err != nil {
		return nil, errcode.ERR_INTERNAL
	}
	if s.Welcome != nil && s.Welcome.ExpireAt > now {
		items = append(items, proto.Clone(s.Welcome).(*pb.MailItem))
	}
	slices.SortFunc(items, func(a, b *pb.MailItem) int {
		if a.CreatedAt != b.CreatedAt {
			return cmp.Compare(b.CreatedAt, a.CreatedAt)
		}
		return cmp.Compare(b.MailId, a.MailId)
	})
	out := new(pb.MailListResp)
	for _, v := range items {
		flags := s.Mail[v.MailId]
		if flags.Deleted {
			continue
		}
		v.Read, v.Claimed = flags.Read, flags.Claimed
		if !v.Read {
			out.UnreadCount++
		}
		out.Mails = append(out.Mails, v)
	}
	return out, 0
}
func (m *Module) list(s *repo.PlayerState, _ *pb.MailListReq) (proto.Message, errcode.Code) {
	m.prepare(s)
	return m.inbox(s)
}
func (m *Module) claim(s *repo.PlayerState, q *pb.MailClaimReq) (proto.Message, errcode.Code) {
	if q.MailId < 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	m.prepare(s)
	box, code := m.inbox(s)
	if code != 0 {
		return nil, code
	}
	out := new(pb.MailClaimResp)
	c := m.cfg.Current()
	for _, v := range box.Mails {
		if q.MailId != 0 && q.MailId != v.MailId {
			continue
		}
		if v.Claimed {
			if q.MailId != 0 {
				return nil, errcode.ERR_ALREADY_CLAIMED
			}
			continue
		}
		var drops []config.Reward
		for _, a := range v.Attachments {
			if a.Count <= 0 || a.Count > math.MaxInt32 {
				return nil, errcode.ERR_INVALID_ARGUMENT
			}
			spec := config.Reward{Kind: a.Kind, ID: a.Id, Count: int32(a.Count)}
			if !c.ValidAttachment(spec) {
				return nil, errcode.ERR_CONFIG_NOT_FOUND
			}
			drops = append(drops, spec)
		}
		items, ok := reward.GrantBatch(s, c, fmt.Sprintf("mail:%d", v.MailId), drops)
		if !ok {
			return nil, errcode.ERR_INTERNAL
		}
		s.Mail[v.MailId] = repo.MailFlags{Read: true, Claimed: true, Expires: v.ExpireAt}
		out.ClaimedIds = append(out.ClaimedIds, v.MailId)
		out.Rewards = append(out.Rewards, items...)
	}
	if q.MailId != 0 && len(out.ClaimedIds) == 0 {
		return nil, errcode.ERR_MAIL_NOT_FOUND
	}
	return out, 0
}
func (m *Module) remove(s *repo.PlayerState, q *pb.MailDeleteReq) (proto.Message, errcode.Code) {
	if q.MailId < 0 {
		return nil, errcode.ERR_INVALID_ARGUMENT
	}
	m.prepare(s)
	box, code := m.inbox(s)
	if code != 0 {
		return nil, code
	}
	out := new(pb.MailDeleteResp)
	for _, v := range box.Mails {
		if q.MailId != 0 && q.MailId != v.MailId {
			continue
		}
		if !v.Claimed && len(v.Attachments) > 0 {
			if q.MailId != 0 {
				return nil, errcode.ERR_MAIL_UNCLAIMED
			}
			continue
		}
		if q.MailId == 0 && !v.Read {
			continue
		}
		s.Mail[v.MailId] = repo.MailFlags{Deleted: true, Expires: v.ExpireAt}
		out.DeletedIds = append(out.DeletedIds, v.MailId)
	}
	if q.MailId != 0 && len(out.DeletedIds) == 0 {
		return nil, errcode.ERR_MAIL_NOT_FOUND
	}
	return out, 0
}

type SendRequest struct {
	TargetUID              int64 `json:"target_uid"`
	Title, Content, Sender string
	Attachments            []config.Reward
}

func (m *Module) Send(ctx context.Context, q SendRequest) (int64, errcode.Code) {
	if !m.router.Enabled(m.Name()) {
		return 0, errcode.ERR_MODULE_DISABLED
	}
	if q.TargetUID < 0 || strings.TrimSpace(q.Title) == "" || utf8.RuneCountInString(q.Title) > 100 || utf8.RuneCountInString(q.Content) > 1000 || utf8.RuneCountInString(q.Sender) > 40 || len(q.Attachments) > 20 {
		return 0, errcode.ERR_INVALID_ARGUMENT
	}
	if q.Sender == "" {
		q.Sender = "聚义厅"
	}
	t := m.now().Unix()
	v := &pb.MailItem{Title: q.Title, Content: q.Content, Sender: q.Sender, CreatedAt: t, ExpireAt: t + repo.RetentionSeconds}
	cfg := m.cfg.Current()
	for _, r := range q.Attachments {
		if !cfg.ValidAttachment(r) {
			return 0, errcode.ERR_INVALID_ARGUMENT
		}
		v.Attachments = append(v.Attachments, reward.Item(r))
	}
	id, err := m.db.Deliver(ctx, q.TargetUID, v)
	if err != nil {
		return 0, errcode.ERR_INTERNAL
	}
	if m.push != nil {
		for _, uid := range m.push.OnlineUIDs() {
			if q.TargetUID == 0 || uid == q.TargetUID {
				m.notify(uid, id)
			}
		}
	}
	return id, 0
}
func (m *Module) notify(uid, id int64) {
	if m.push == nil || !m.router.Enabled(m.Name()) {
		return
	}
	msg, code := m.router.Inspect(context.Background(), uid, func(s *repo.PlayerState) (proto.Message, errcode.Code) { return m.inbox(s) })
	if code != 0 {
		return
	}
	box := msg.(*pb.MailListResp)
	for _, v := range box.Mails {
		if !v.Read && (id == 0 || id == v.MailId) {
			raw, err := proto.Marshal(&pb.MailNotify{UnreadCount: box.UnreadCount, Latest: v})
			if err == nil {
				m.push.PushToUID(uid, pb.CmdID_CMD_MAIL_NOTIFY, raw)
			}
			return
		}
	}
}
