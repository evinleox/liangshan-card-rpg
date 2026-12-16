// Package codec frames protobuf payloads for TCP and binary WebSocket messages.
package codec

import (
	"encoding/binary"
	"errors"
	"io"
)

const (
	MaxBodyLen = 1 << 20
	headerLen  = 6 // CmdID + Seq, excluding the length prefix
)

var (
	ErrTooLarge  = errors.New("codec: body exceeds 1 MiB")
	ErrShortBody = errors.New("codec: body shorter than command and sequence")
)

type Packet struct {
	CmdID   uint16
	Seq     uint32
	Payload []byte
}

func Encode(p Packet) ([]byte, error) {
	if len(p.Payload) > MaxBodyLen-headerLen {
		return nil, ErrTooLarge
	}
	n := headerLen + len(p.Payload)
	buf := make([]byte, 4+n)
	binary.BigEndian.PutUint32(buf, uint32(n))
	binary.BigEndian.PutUint16(buf[4:], p.CmdID)
	binary.BigEndian.PutUint32(buf[6:], p.Seq)
	copy(buf[10:], p.Payload)
	return buf, nil
}

// Decode consumes one frame. Discard the stream on malformed or truncated input.
func Decode(r io.Reader) (Packet, error) {
	var prefix [4]byte
	if _, err := io.ReadFull(r, prefix[:]); err != nil {
		return Packet{}, err
	}
	n := binary.BigEndian.Uint32(prefix[:])
	if n < headerLen {
		return Packet{}, ErrShortBody
	}
	if n > MaxBodyLen {
		return Packet{}, ErrTooLarge
	}
	body := make([]byte, n)
	if _, err := io.ReadFull(r, body); err != nil {
		if err == io.EOF {
			err = io.ErrUnexpectedEOF
		}
		return Packet{}, err
	}
	return Packet{binary.BigEndian.Uint16(body), binary.BigEndian.Uint32(body[2:]), body[headerLen:]}, nil
}
