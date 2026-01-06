package main

type AppState string

const (
	StateIDLE          AppState = "IDLE"
	StateRECORDING     AppState = "RECORDING"
	StateSESSIONACTIVE AppState = "SESSION_ACTIVE"
)
