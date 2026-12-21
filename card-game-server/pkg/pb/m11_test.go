package pb

import "testing"

func TestM11WireNumbers(t *testing.T) {
	for i, v := range []ErrorCode{ErrorCode_ERR_EQUIP_MAX_LEVEL, ErrorCode_ERR_EQUIP_NO_AFFIX, ErrorCode_ERR_TOWER_FLOOR_LOCKED, ErrorCode_ERR_TOWER_ALREADY_SWEPT, ErrorCode_ERR_TOWER_NO_CLEAR_FLOOR} {
		if int(v) != 55+i {
			t.Fatal(v)
		}
	}
	for start, values := range map[int][]CmdID{
		3017: {CmdID_CMD_EQUIP_ENHANCE_REQ, CmdID_CMD_EQUIP_ENHANCE_RESP, CmdID_CMD_EQUIP_REFORGE_REQ, CmdID_CMD_EQUIP_REFORGE_RESP, CmdID_CMD_BOND_LIST_REQ, CmdID_CMD_BOND_LIST_RESP},
		7101: {CmdID_CMD_TOWER_INFO_REQ, CmdID_CMD_TOWER_INFO_RESP, CmdID_CMD_TOWER_CHALLENGE_REQ, CmdID_CMD_TOWER_CHALLENGE_RESP, CmdID_CMD_TOWER_SWEEP_REQ, CmdID_CMD_TOWER_SWEEP_RESP, CmdID_CMD_TOWER_RANK_REQ, CmdID_CMD_TOWER_RANK_RESP},
	} {
		for i, v := range values {
			if int(v) != start+i {
				t.Fatal(v)
			}
		}
	}
	if new(TowerChallengeResp).ProtoReflect().Descriptor().Fields().ByName("replay_id").Number() != 10 {
		t.Fatal("wrong replay tag")
	}
}
