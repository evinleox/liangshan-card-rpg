package gate

import (
	"bytes"
	"errors"
	"net"
	"sync"
	"time"

	"card-game-server/pkg/codec"
	"card-game-server/pkg/pb"

	"golang.org/x/net/websocket"
	"google.golang.org/protobuf/proto"
)

// A WS message must be one binary codec frame, including its length prefix.
var binaryPacket = websocket.Codec{Unmarshal: func(data []byte, kind byte, dst any) error {
	if kind != websocket.BinaryFrame {
		return errors.New("expected binary websocket frame")
	}
	r := bytes.NewReader(data)
	p, err := codec.Decode(r)
	if err != nil {
		return err
	}
	if r.Len() != 0 {
		return errors.New("trailing bytes after packet")
	}
	*dst.(*codec.Packet) = p
	return nil
}}

type session struct {
	ready bool // protected by Server.mu
	net.Conn
	uid     int64
	writeMu sync.Mutex
	closed  bool
}

func (c *session) read(timeout time.Duration) (codec.Packet, error) {
	if err := c.SetReadDeadline(time.Now().Add(timeout)); err != nil {
		return codec.Packet{}, err
	}
	if ws, ok := c.Conn.(*websocket.Conn); ok {
		var p codec.Packet
		err := binaryPacket.Receive(ws, &p)
		return p, err
	}
	return codec.Decode(c.Conn)
}

func (c *session) send(cmd pb.CmdID, seq uint32, msg proto.Message) error {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	if c.closed {
		return net.ErrClosed
	}
	return c.write(cmd, seq, msg)
}
func (c *session) write(cmd pb.CmdID, seq uint32, msg proto.Message) error {
	payload, err := proto.Marshal(msg)
	if err != nil {
		return err
	}
	return c.writeRaw(cmd, seq, payload)
}
func (c *session) sendRaw(cmd pb.CmdID, seq uint32, data []byte) error {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	if c.closed {
		return net.ErrClosed
	}
	return c.writeRaw(cmd, seq, data)
}
func (c *session) writeRaw(cmd pb.CmdID, seq uint32, payload []byte) error {
	data, err := codec.Encode(codec.Packet{CmdID: uint16(cmd), Seq: seq, Payload: payload})
	if err != nil {
		return err
	}
	if err := c.SetWriteDeadline(time.Now().Add(3 * time.Second)); err != nil {
		return err
	}
	_, err = c.Write(data)
	return err
}
func (c *session) finish(reason pb.KickReason) {
	c.writeMu.Lock()
	defer c.writeMu.Unlock()
	if c.closed {
		return
	}
	c.closed = true
	if reason != pb.KickReason_REASON_UNSPECIFIED {
		_ = c.write(pb.CmdID_CMD_KICK_NOTIFY, 0, &pb.KickNotify{Reason: reason})
	}
	_ = c.SetWriteDeadline(time.Now().Add(time.Second))
	_ = c.Close()
}
