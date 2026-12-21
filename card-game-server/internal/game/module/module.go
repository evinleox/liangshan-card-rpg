// Package module is the composition root. Child modules do not import one another.
package module

import (
	"card-game-server/internal/cross"
	"card-game-server/internal/game/module/arena"
	"card-game-server/internal/game/module/battlepass"
	"card-game-server/internal/game/module/campaign"
	"card-game-server/internal/game/module/chat"
	"card-game-server/internal/game/module/crossboss"
	"card-game-server/internal/game/module/gacha"
	"card-game-server/internal/game/module/hero"
	"card-game-server/internal/game/module/mail"
	"card-game-server/internal/game/module/monthlycard"
	"card-game-server/internal/game/module/quest"
	"card-game-server/internal/game/module/shop"
	"card-game-server/internal/game/module/tower"
	"card-game-server/internal/game/router"
	"card-game-server/internal/repo"
	"card-game-server/internal/repo/memory"
	"card-game-server/pkg/config"
)

type Module interface {
	Name() string
	Register(*router.Router)
}

type Registry struct {
	Mail    *mail.Module
	Chat    *chat.Module
	r       *router.Router
	modules map[string]Module
}

func NewRegistry(r *router.Router) *Registry { return &Registry{r: r, modules: map[string]Module{}} }
func (reg *Registry) Register(m Module) {
	name := m.Name()
	if name == "" || reg.modules[name] != nil {
		panic("invalid or duplicate module: " + name)
	}
	m.Register(reg.r.ForModule(name))
	reg.modules[name] = m
}

func RegisterAll(r *router.Router, c config.Source) *Registry {
	clock := cross.SystemClock{}
	return RegisterWithCross(r, c, cross.New(c, clock), clock)
}

// RegisterWithCross lets independent Game nodes share a single war-zone service.
func RegisterWithCross(r *router.Router, c config.Source, client cross.Client, clock cross.Clock) *Registry {
	return RegisterServices(r, c, client, clock, new(memory.Social), nil)
}
func RegisterServices(r *router.Router, c config.Source, client cross.Client, clock cross.Clock, db repo.Social, push repo.Push) *Registry {
	reg := NewRegistry(r)
	reg.Mail = mail.New(c, db, clock.Now, push)
	reg.Chat = chat.New(c, db, clock.Now, push)
	reg.Register(quest.New(c, clock.Now))
	reg.Register(reg.Mail)
	reg.Register(reg.Chat)
	reg.Register(hero.NewWithClock(c, clock.Now))
	reg.Register(crossboss.New(c, client))
	reg.Register(gacha.New(c))
	reg.Register(campaign.New(c))
	reg.Register(tower.New(c, clock.Now))
	reg.Register(arena.New(c, r.Snapshots()))
	reg.Register(shop.New(c))
	reg.Register(monthlycard.New(c))
	reg.Register(battlepass.New(c))
	return reg
}
