package main

import (
	"net/http"
	"sync"

	"github.com/gorilla/websocket"
)

type WS struct {
	upgrader websocket.Upgrader

	mu      sync.Mutex
	clients map[*websocket.Conn]bool
}

func NewWS() *WS {
	return &WS{
		upgrader: websocket.Upgrader{
			CheckOrigin: func(r *http.Request) bool { return true },
		},
		clients: map[*websocket.Conn]bool{},
	}
}

func (w *WS) Handle(app *App) http.HandlerFunc {
	return func(rw http.ResponseWriter, r *http.Request) {
		conn, err := w.upgrader.Upgrade(rw, r, nil)
		if err != nil {
			return
		}
		w.mu.Lock()
		w.clients[conn] = true
		w.mu.Unlock()

		app.broadcastState()

		for {
			if _, _, err := conn.ReadMessage(); err != nil {
				break
			}
		}
		w.mu.Lock()
		delete(w.clients, conn)
		w.mu.Unlock()
		_ = conn.Close()
	}
}

func (w *WS) BroadcastJSON(v any) {
	w.mu.Lock()
	defer w.mu.Unlock()
	for c := range w.clients {
		_ = c.WriteJSON(v)
	}
}
