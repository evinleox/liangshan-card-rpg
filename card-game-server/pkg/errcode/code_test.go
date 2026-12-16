package errcode

import (
	"card-game-server/pkg/pb"
	"testing"
)

func TestResponseCodes(t *testing.T) {
	if OK != 0 {
		t.Fatal("success must be zero")
	}
	messages := pb.File_client_proto.Messages()
	for i := 0; i < messages.Len(); i++ {
		m := messages.Get(i)
		if f := m.Fields().ByName("code"); f != nil {
			if f.Enum() != OK.Descriptor() || f.Number() != 1 {
				t.Errorf("%s: inconsistent status field", m.Name())
			}
		}
	}
}
