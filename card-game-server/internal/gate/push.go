package gate

import "card-game-server/pkg/pb"

func (s *Server) OnlineUIDs() []int64 {
	s.mu.Lock()
	defer s.mu.Unlock()
	ids := make([]int64, 0, len(s.online))
	for id, c := range s.online {
		if c.ready {
			ids = append(ids, id)
		}
	}
	return ids
}
func (s *Server) PushToUID(uid int64, cmd pb.CmdID, payload []byte) {
	s.mu.Lock()
	c := s.online[uid]
	active := c != nil && c.ready && !s.closing
	s.mu.Unlock()
	if active {
		if err := c.sendRaw(cmd, 0, payload); err != nil {
			_ = c.Close()
		}
	}
}
func (s *Server) Broadcast(cmd pb.CmdID, payload []byte) {
	for _, id := range s.OnlineUIDs() {
		s.PushToUID(id, cmd, payload)
	}
}
