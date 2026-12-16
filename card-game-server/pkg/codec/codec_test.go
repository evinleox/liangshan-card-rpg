package codec

import (
	"bytes"
	"encoding/binary"
	"io"
	"testing"
	"testing/iotest"
)

func TestStickyFrames(t *testing.T) {
	packets := []Packet{{1001, 0x01020304, []byte{8, 1}}, {1003, 0xffffffff, nil}, {4001, 0, []byte("xyz")}}
	var stream bytes.Buffer
	for i, p := range packets {
		b, err := Encode(p)
		if err != nil {
			t.Fatal(err)
		}
		if i == 0 && !bytes.Equal(b, []byte{0, 0, 0, 8, 3, 233, 1, 2, 3, 4, 8, 1}) {
			t.Fatalf("wire %x", b)
		}
		stream.Write(b)
	}
	for _, p := range packets {
		check(t, &stream, p)
	}
	if _, err := Decode(&stream); err != io.EOF {
		t.Fatal(err)
	}
}
func check(t *testing.T, r io.Reader, want Packet) {
	t.Helper()
	p, err := Decode(r)
	if err != nil || p.CmdID != want.CmdID || p.Seq != want.Seq || !bytes.Equal(p.Payload, want.Payload) {
		t.Fatalf("cmd=%d seq=%d payload length=%d err=%v", p.CmdID, p.Seq, len(p.Payload), err)
	}
}
func TestHalfFrame(t *testing.T) {
	p := Packet{2001, 42, []byte("fragment")}
	b, err := Encode(p)
	if err != nil {
		t.Fatal(err)
	}
	check(t, iotest.OneByteReader(bytes.NewReader(b)), p)
	for i := 1; i < len(b); i++ {
		check(t, io.MultiReader(bytes.NewReader(b[:i]), bytes.NewReader(b[i:])), p)
		if _, err := Decode(bytes.NewReader(b[:i])); err != io.ErrUnexpectedEOF {
			t.Fatalf("cut %d: %v", i, err)
		}
	}
}
func TestLengthLimits(t *testing.T) {
	p := Packet{1, 2, bytes.Repeat([]byte{7}, MaxBodyLen-6)}
	b, err := Encode(p)
	if err != nil {
		t.Fatal(err)
	}
	check(t, bytes.NewReader(b), p)
	p.Payload = append(p.Payload, 1)
	if _, err := Encode(p); err != ErrTooLarge {
		t.Fatal(err)
	}
	for n, want := range map[uint32]error{0: ErrShortBody, 5: ErrShortBody, MaxBodyLen + 1: ErrTooLarge, 0xffffffff: ErrTooLarge} {
		r := bytes.NewReader(binary.BigEndian.AppendUint32(nil, n))
		if _, err := Decode(r); err != want {
			t.Fatalf("size %d: %v", n, err)
		}
	}
}
