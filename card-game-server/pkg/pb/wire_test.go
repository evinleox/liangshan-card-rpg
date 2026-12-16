package pb_test

import (
	"bytes"
	"card-game-server/pkg/codec"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
	"testing"
)

func TestAuthFrame(t *testing.T) {
	msg := &pb.AuthReq{Uid: 10001, Token: "test"}
	payload, err := proto.Marshal(msg)
	if err != nil {
		t.Fatal(err)
	}
	b, err := codec.Encode(codec.Packet{CmdID: uint16(pb.CmdID_CMD_AUTH_REQ), Seq: 17, Payload: payload})
	if err != nil {
		t.Fatal(err)
	}
	p, err := codec.Decode(bytes.NewReader(b))
	if err != nil || p.CmdID != 1001 || p.Seq != 17 {
		t.Fatal(p, err)
	}
	var got pb.AuthReq
	if err := proto.Unmarshal(p.Payload, &got); err != nil || !proto.Equal(msg, &got) {
		t.Fatal(&got, err)
	}
}
func TestRarityWire(t *testing.T) {
	if pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ != 3009 || pb.CmdID_CMD_UPGRADE_HERO_RARITY_RESP != 3010 || pb.ErrorCode_ERR_HERO_MAX_RARITY != 35 {
		t.Fatal("wire numbers changed")
	}
	for _, msg := range []proto.Message{
		&pb.UpgradeHeroRarityReq{HeroId: 1001},
		&pb.UpgradeHeroRarityResp{Hero: &pb.Hero{HeroId: 1001, Rarity: "SR"}, Remaining: &pb.Item{ItemId: 201001, Count: 10}, Gold: 10000},
		&pb.UpgradeHeroRarityResp{Code: pb.ErrorCode_ERR_HERO_MAX_RARITY},
	} {
		data, err := proto.Marshal(msg)
		if err != nil {
			t.Fatal(err)
		}
		out := msg.ProtoReflect().New().Interface()
		if err := proto.Unmarshal(data, out); err != nil || !proto.Equal(msg, out) {
			t.Fatal(out, err)
		}
	}
}
