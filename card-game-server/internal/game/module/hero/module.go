package hero

import (
	"time"

	"card-game-server/internal/game/router"
	"card-game-server/pkg/config"
	"card-game-server/pkg/pb"
)

type Module struct {
	cfg config.Source
	now func() time.Time
}

func New(c config.Source) *Module                                { return NewWithClock(c, time.Now) }
func NewWithClock(c config.Source, now func() time.Time) *Module { return &Module{cfg: c, now: now} }
func (*Module) Name() string                                     { return "hero" }
func (m *Module) Register(r *router.Router) {
	router.BindDurable(r, pb.CmdID_CMD_EQUIP_ENHANCE_REQ, m.enhance)
	router.BindDurable(r, pb.CmdID_CMD_EQUIP_REFORGE_REQ, m.reforge)
	router.BindQuery(r, pb.CmdID_CMD_BOND_LIST_REQ, m.bonds)
	router.Bind(r, pb.CmdID_CMD_EQUIP_TITLE_REQ, m.equipTitle)
	router.BindQuery(r, pb.CmdID_CMD_PLAYER_INFO_REQ, m.info)
	router.BindQuery(r, pb.CmdID_CMD_BAG_LIST_REQ, m.bag)
	router.BindQuery(r, pb.CmdID_CMD_HERO_LIST_REQ, m.list)
	router.Bind(r, pb.CmdID_CMD_SYNTHESIZE_HERO_REQ, m.synthesize)
	router.Bind(r, pb.CmdID_CMD_UPGRADE_HERO_RARITY_REQ, m.rarity)
	router.Bind(r, pb.CmdID_CMD_UPGRADE_HERO_STAR_REQ, m.star)
	router.Bind(r, pb.CmdID_CMD_SYNTHESIZE_WEAPON_REQ, m.weapon)
	router.Bind(r, pb.CmdID_CMD_EQUIP_ITEM_REQ, m.equip)
	router.Bind(r, pb.CmdID_CMD_UNEQUIP_ITEM_REQ, m.unequip)
	router.Bind(r, pb.CmdID_CMD_SET_FORMATION_REQ, m.formation)
}
