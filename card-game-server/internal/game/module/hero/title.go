package hero

import (
	"card-game-server/internal/repo"
	"card-game-server/pkg/errcode"
	"card-game-server/pkg/pb"

	"google.golang.org/protobuf/proto"
)

func (m *Module) equipTitle(s *repo.PlayerState, q *pb.EquipTitleReq) (proto.Message, errcode.Code) {
	if q.TitleId != 0 {
		t, ok := s.Titles[q.TitleId]
		if !ok {
			return nil, errcode.ERR_TITLE_NOT_OWNED
		}
		if m.now().Unix() >= t.ExpireAt {
			return nil, errcode.ERR_TITLE_EXPIRED
		}
	}
	s.EquippedTitleID = q.TitleId
	return &pb.EquipTitleResp{EquippedTitleId: q.TitleId}, errcode.OK
}
