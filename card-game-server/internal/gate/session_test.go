package gate

import (
	"testing"

	"card-game-server/pkg/codec"

	"golang.org/x/net/websocket"
)

func TestBinaryPacketBoundary(t *testing.T) {
	b, err := codec.Encode(codec.Packet{CmdID: 1003, Seq: 12})
	if err != nil {
		t.Fatal(err)
	}
	var out codec.Packet
	if err := binaryPacket.Unmarshal(b, websocket.BinaryFrame, &out); err != nil || out.Seq != 12 {
		t.Fatal(err, out)
	}
	if binaryPacket.Unmarshal(b, websocket.TextFrame, &out) == nil {
		t.Fatal("text frame accepted")
	}
	if binaryPacket.Unmarshal(append(b, b...), websocket.BinaryFrame, &out) == nil {
		t.Fatal("two packets accepted")
	}
	if binaryPacket.Unmarshal(b[:6], websocket.BinaryFrame, &out) == nil {
		t.Fatal("truncated message accepted")
	}
}
