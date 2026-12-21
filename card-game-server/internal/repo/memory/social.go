package memory

import (
	"card-game-server/internal/repo"
	"card-game-server/pkg/pb"
	"context"
	"google.golang.org/protobuf/proto"
	"slices"
	"sync"
)

type delivery struct {
	uid  int64
	item *pb.MailItem
}
type replay struct {
	expires int64
	v       *pb.ReplayGetResp
}
type Social struct {
	mu      sync.Mutex
	next    int64
	mail    []delivery
	reports []replay
}

func (s *Social) Deliver(ctx context.Context, id int64, m *pb.MailItem) (int64, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return 0, err
	}
	s.next++
	v := proto.Clone(m).(*pb.MailItem)
	v.MailId = s.next + 1
	s.mail = slices.DeleteFunc(s.mail, func(d delivery) bool { return d.item.ExpireAt <= m.CreatedAt })
	s.mail = append(s.mail, delivery{id, v})
	return v.MailId, nil
}
func (s *Social) Inbox(ctx context.Context, id, now int64) ([]*pb.MailItem, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var out []*pb.MailItem
	for _, d := range s.mail {
		if (d.uid == 0 || d.uid == id) && d.item.ExpireAt > now {
			out = append(out, proto.Clone(d.item).(*pb.MailItem))
		}
	}
	return out, ctx.Err()
}
func (s *Social) SaveReplay(ctx context.Context, v *pb.ReplayGetResp, now int64) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if err := ctx.Err(); err != nil {
		return err
	}
	if len(s.reports) >= repo.ReplayLimit {
		s.reports = slices.Delete(s.reports, 0, 1)
	}
	s.reports = append(s.reports, replay{now + repo.RetentionSeconds, proto.Clone(v).(*pb.ReplayGetResp)})
	return nil
}
func (s *Social) Replay(ctx context.Context, id string, now int64) (*pb.ReplayGetResp, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for _, r := range s.reports {
		if r.v.ReplayId == id && r.expires > now {
			return proto.Clone(r.v).(*pb.ReplayGetResp), ctx.Err()
		}
	}
	return nil, repo.ErrNotFound
}
