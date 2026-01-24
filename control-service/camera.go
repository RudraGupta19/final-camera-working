package main

import (
	"encoding/json"
	"fmt"
	"net/http"
	"time"
)

type cameraColorsReq struct {
	Brightness *int `json:"brightness"`
	Contrast   *int `json:"contrast"`
	Saturation *int `json:"saturation"`
	Hue        *int `json:"hue"`
}

type cameraVisualsReq struct {
	Zoom      *float64 `json:"zoom"`
	Sharpness *float64 `json:"sharpness"`
}

type cameraWhiteReq struct {
	Temperature *int `json:"temperature"`
}

type cameraExposureReq struct {
	LowLightGain *float64 `json:"lowLightGain"`
}

type cameraRGBReq struct {
	Gain *float64 `json:"gain"`
}

func (a *App) handleCameraColors(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	var req cameraColorsReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	args := []string{"post", "cv40:/0/camera/0/colors"}
	if req.Brightness != nil {
		args = append(args, "-d", fmt.Sprintf("brightness=%d", clampInt(*req.Brightness, 0, 100)))
	}
	if req.Contrast != nil {
		args = append(args, "-d", fmt.Sprintf("contrast=%d", clampInt(*req.Contrast, 0, 100)))
	}
	if req.Saturation != nil {
		args = append(args, "-d", fmt.Sprintf("saturation=%d", clampInt(*req.Saturation, 0, 200)))
	}
	if req.Hue != nil {
		args = append(args, "-d", fmt.Sprintf("hue=%d", clampInt(*req.Hue, -180, 180)))
	}
	if len(args) == 2 {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	res, err := a.cv40.Run(2*time.Second, args...)
	if err != nil || res.ExitCode != 0 {
		writeFail(rw, "cv40_error", http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "durationMs": res.DurationMs})
}

func (a *App) handleCameraVisuals(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	var req cameraVisualsReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	args := []string{"post", "cv40:/0/camera/0/visuals"}
	if req.Zoom != nil {
		z := clampFloat(*req.Zoom, 1.0, 4.0)
		args = append(args, "-d", fmt.Sprintf("zoom=%.2f", z))
	}
	if req.Sharpness != nil {
		s := clampFloat(*req.Sharpness, 0.5, 4.0)
		args = append(args, "-d", fmt.Sprintf("sharpness=%.2f", s))
	}
	if len(args) == 2 {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	res, err := a.cv40.Run(2*time.Second, args...)
	if err != nil || res.ExitCode != 0 {
		writeFail(rw, "cv40_error", http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "durationMs": res.DurationMs})
}

func (a *App) handleCameraWhite(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	var req cameraWhiteReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	if req.Temperature == nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	t := clampInt(*req.Temperature, 2000, 8000)
	res, err := a.cv40.Run(2*time.Second, "post", "cv40:/0/camera/0/white", "-d", fmt.Sprintf("temperature=%d", t))
	if err != nil || res.ExitCode != 0 {
		writeFail(rw, "cv40_error", http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "durationMs": res.DurationMs})
}

func (a *App) handleCameraExposure(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	var req cameraExposureReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	if req.LowLightGain == nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	g := clampFloat(*req.LowLightGain, 0.0, 10.0)
	res, err := a.cv40.Run(2*time.Second, "post", "cv40:/0/camera/0/exposure", "-d", fmt.Sprintf("lowLightGain=%.2f", g))
	if err != nil || res.ExitCode != 0 {
		writeFail(rw, "cv40_error", http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "durationMs": res.DurationMs})
}

func (a *App) handleCameraRGB(rw http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeFail(rw, "method_not_allowed", http.StatusMethodNotAllowed)
		return
	}
	var req cameraRGBReq
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	if req.Gain == nil {
		writeFail(rw, "bad_request", http.StatusBadRequest)
		return
	}
	g := clampFloat(*req.Gain, 0.0, 10.0)
	res, err := a.cv40.Run(2*time.Second, "post", "cv40:/0/camera/0", "-d", fmt.Sprintf("rgb_gains=[%.2f,%.2f,%.2f]", g, g, g))
	if err != nil || res.ExitCode != 0 {
		writeFail(rw, "cv40_error", http.StatusInternalServerError)
		return
	}
	writeOK(rw, map[string]any{"status": "ok", "durationMs": res.DurationMs})
}

func clampInt(v, lo, hi int) int {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

func clampFloat(v, lo, hi float64) float64 {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

