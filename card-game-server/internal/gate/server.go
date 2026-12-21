// Package gate authenticates long-lived TCP and WebSocket sessions.
package gate

import (
	"context"
	"errors"
	"net"
	"net/http"
	"sync"
	"time"

	"card-game-server/internal/game/actor"
	"card-game-server/internal/game/router"

	"card-game-server/pkg/codec"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"golang.org/x/net/websocket"
	"google.golang.org/protobuf/proto"
)

type Tokens interface {
	Consume(int64, string) errcode.Code
}
type Game interface {
	Online(context.Context, int64) errcode.Code
	Offline(context.Context, int64) error
	Request(context.Context, int64, pb.CmdID, []byte) ([]byte, error)
}
type LocalGame struct {
	Router *router.Router
	Actors *actor.ActorManager
}

func (g LocalGame) Online(ctx context.Context, uid int64) errcode.Code {
	a, err := g.Actors.GetOrLoad(uid)
	if err != nil {
		return errcode.ERR_SERVER_BUSY
	}
	_, code := a.Send(ctx, g.Router.Login)
	return code
}
func (g LocalGame) Ready(uid int64) { g.Router.Ready(uid) }
func (g LocalGame) Offline(ctx context.Context, uid int64) error {
	a, err := g.Actors.GetOrLoad(uid)
	if err != nil {
		return err
	}
	return a.Offline(ctx)
}

type Server struct {
	tokens   Tokens
	game     Game
	timeout  time.Duration
	mu       sync.Mutex
	sessions map[*session]struct{}
	online   map[int64]*session
	closing  bool
	wg       sync.WaitGroup
}

func New(tokens Tokens, game *router.Router, actors *actor.ActorManager, timeout time.Duration) *Server {
	return NewRemote(tokens, LocalGame{game, actors}, timeout)
}
func NewRemote(tokens Tokens, game Game, timeout time.Duration) *Server {
	if timeout <= 0 {
		timeout = 60 * time.Second
	}
	return &Server{tokens: tokens, game: game, timeout: timeout, sessions: map[*session]struct{}{}, online: map[int64]*session{}}
}

func (s *Server) ServeTCP(l net.Listener) error {
	for {
		conn, err := l.Accept()
		if err != nil {
			return err
		}
		if c := s.track(conn); c != nil {
			go s.serve(c)
		}
	}
}
func (s *Server) WebSocket() http.Handler {
	return websocket.Server{Handler: func(ws *websocket.Conn) {
		ws.MaxPayloadBytes = codec.MaxBodyLen + 4
		ws.PayloadType = websocket.BinaryFrame
		if c := s.track(ws); c != nil {
			s.serve(c)
		}
	}}
}
func (s *Server) track(conn net.Conn) *session {
	s.mu.Lock()
	if s.closing {
		s.mu.Unlock()
		_ = conn.Close()
		return nil
	}
	c := &session{Conn: conn}
	s.sessions[c] = struct{}{}
	s.wg.Add(1)
	s.mu.Unlock()
	return c
}

func (s *Server) release(c *session) {
	defer s.wg.Done()
	c.finish(pb.KickReason_REASON_UNSPECIFIED)
	s.mu.Lock()
	delete(s.sessions, c)
	current := s.online[c.uid] == c
	if current {
		delete(s.online, c.uid)
	}
	s.mu.Unlock()
	if current {
		_ = s.game.Offline(context.Background(), c.uid)
	}
}
func (s *Server) authenticate(c *session, p codec.Packet) errcode.Code {
	if pb.CmdID(p.CmdID) != pb.CmdID_CMD_AUTH_REQ {
		return errcode.ERR_AUTH_REQUIRED
	}
	q := new(pb.AuthReq)
	if err := proto.Unmarshal(p.Payload, q); err != nil {
		return errcode.ERR_INVALID_PACKET
	}
	if code := s.tokens.Consume(q.Uid, q.Token); code != errcode.OK {
		return code
	}
	if code := s.game.Online(context.Background(), q.Uid); code != errcode.OK {
		return code
	}
	s.mu.Lock()
	if s.closing {
		s.mu.Unlock()
		return errcode.ERR_SERVER_BUSY
	}
	c.uid = q.Uid
	old := s.online[q.Uid]
	s.online[q.Uid] = c
	s.mu.Unlock()
	if old != nil {
		old.finish(pb.KickReason_REASON_DUPLICATE_LOGIN)
	}
	return errcode.OK
}

func (s *Server) serve(c *session) {
	defer s.release(c)
	first, err := c.read(s.timeout)
	if err != nil {
		return
	}
	code := s.authenticate(c, first)
	if c.send(pb.CmdID_CMD_AUTH_RESP, first.Seq, &pb.AuthResp{Code: code}) != nil || code != errcode.OK {
		return
	}
	s.mu.Lock()
	c.ready = true
	s.mu.Unlock()
	if g, ok := s.game.(interface{ Ready(int64) }); ok {
		g.Ready(c.uid)
	}
	for {
		p, err := c.read(s.timeout)
		if err != nil {
			var ne net.Error
			if errors.As(err, &ne) && ne.Timeout() {
				c.finish(pb.KickReason_REASON_HEARTBEAT_TIMEOUT)
			}
			return
		}
		s.mu.Lock()
		current, closing := s.online[c.uid] == c, s.closing
		s.mu.Unlock()
		if closing {
			c.finish(pb.KickReason_REASON_SHUTDOWN)
			return
		}
		if !current {
			c.finish(pb.KickReason_REASON_DUPLICATE_LOGIN)
			return
		}
		cmd := pb.CmdID(p.CmdID)
		var data []byte
		if cmd == pb.CmdID_CMD_HEARTBEAT_REQ {
			resp := &pb.HeartbeatResp{ServerTime: time.Now().Unix()}
			if proto.Unmarshal(p.Payload, new(pb.HeartbeatReq)) != nil {
				resp.Code = errcode.ERR_INVALID_PACKET
			}
			data, err = proto.Marshal(resp)
		} else {
			data, err = s.game.Request(context.Background(), c.uid, cmd, p.Payload)
		}
		if err != nil {
			data, _ = proto.Marshal(&pb.Error{Code: errcode.ERR_SERVER_BUSY})
		}
		if err := c.sendRaw(cmd+1, p.Seq, data); err != nil {
			return
		}
	}
}

func (g LocalGame) Request(ctx context.Context, uid int64, cmd pb.CmdID, data []byte) ([]byte, error) {
	req := g.Router.NewRequest(cmd)
	if req == nil {
		return proto.Marshal(&pb.Error{Code: errcode.ERR_UNKNOWN_CMD})
	}
	if err := proto.Unmarshal(data, req); err != nil {
		return proto.Marshal(&pb.Error{Code: errcode.ERR_INVALID_PACKET})
	}
	resp, _ := g.Router.Dispatch(ctx, uid, cmd, req)
	return proto.Marshal(resp)
}

// Shutdown also covers hijacked WS connections, which http.Server does not drain.
func (s *Server) Shutdown(ctx context.Context) error {
	s.mu.Lock()
	s.closing = true
	for c := range s.sessions {
		go c.finish(pb.KickReason_REASON_SHUTDOWN)
	}
	s.mu.Unlock()
	done := make(chan struct{})
	go func() { s.wg.Wait(); close(done) }()
	select {
	case <-ctx.Done():
		return ctx.Err()
	case <-done:
		return nil
	}
}
