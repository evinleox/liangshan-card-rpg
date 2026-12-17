package pb_test

import (
	"bytes"
	"testing"

	"card-game-server/pkg/codec"
	"card-game-server/pkg/pb"
	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/reflect/protoreflect"
)

func TestEconomyWire(t *testing.T) {
	info := &pb.PlayerInfoResp{Uid: 72, Diamond: 1 << 35, Gold: 1 << 36, ArenaCoin: 1 << 40, BossCoin: 1 << 41}
	fields := info.ProtoReflect().Descriptor().Fields()
	for i, name := range []string{"code", "uid", "nickname", "diamond", "gold", "max_stage_id", "pvp_score", "formations", "titles", "equipped_title_id", "arena_coin", "boss_coin"} {
		f := fields.ByName(protoreflect.Name(name))
		if f == nil || int(f.Number()) != i+1 {
			t.Fatal("wrong tag", name)
		}
	}
	for _, v := range []struct {
		cmd pb.CmdID
		msg proto.Message
	}{
		{pb.CmdID_CMD_PLAYER_INFO_RESP, info},
		{pb.CmdID_CMD_ARENA_CHALLENGE_RESP, &pb.ArenaChallengeResp{Score: 80, Rank: 2, Rewards: []*pb.Reward{{Kind: "arena_coin", Count: 120}}}},
		{pb.CmdID_CMD_SHOP_LIST_REQ, &pb.ShopListReq{Tab: "crossboss"}},
		{pb.CmdID_CMD_SHOP_LIST_RESP, &pb.ShopListResp{Goods: []*pb.ShopGoods{{GoodsId: 201, Tab: "crossboss", Name: "武松碎片", Currency: "boss_coin"}}}},
	} {
		payload, err := proto.Marshal(v.msg)
		if err != nil {
			t.Fatal(err)
		}
		raw, err := codec.Encode(codec.Packet{CmdID: uint16(v.cmd), Payload: payload})
		if err != nil {
			t.Fatal(err)
		}
		packet, err := codec.Decode(bytes.NewReader(raw))
		if err != nil || packet.CmdID != uint16(v.cmd) {
			t.Fatal(err)
		}
		dst := v.msg.ProtoReflect().New().Interface()
		if err = proto.Unmarshal(packet.Payload, dst); err != nil || !proto.Equal(v.msg, dst) {
			t.Fatal(dst, err)
		}
	}
	// Pre-M9 diamond and gold encoded as varints at tags 4 and 5.
	old := new(pb.PlayerInfoResp)
	if err := proto.Unmarshal([]byte{0x20, 7, 0x28, 9}, old); err != nil || old.Gold != 9 || old.Diamond != 7 || old.BossCoin != 0 || old.ArenaCoin != 0 {
		t.Fatal(old, err)
	}
}
