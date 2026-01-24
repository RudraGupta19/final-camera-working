package main

import (
	"encoding/json"
	"fmt"
	"log"
	"net/http"

	lt "lt/client/go"
)

type Bridge struct {
	client lt.Client
}

type FileReq struct {
	Media    string `json:"media"`
	Location string `json:"location"`
}
type DataReq struct {
	Media     string  `json:"media"`
	Source    string  `json:"source"`
	Size      [2]int  `json:"size"`
	Framerate float64 `json:"framerate"`
}
type JobReq struct {
	JobURL string `json:"jobUrl"`
}
type JobURLResp struct {
	JobURL string `json:"jobUrl"`
}
type OkResp struct {
	Ok bool `json:"ok"`
}

type CameraColorsReq struct {
	Brightness *int `json:"brightness"`
	Contrast   *int `json:"contrast"`
	Saturation *int `json:"saturation"`
	Hue        *int `json:"hue"`
}
type CameraVisualsReq struct {
	Zoom      *float64 `json:"zoom"`
	Sharpness *float64 `json:"sharpness"`
}
type CameraWhiteReq struct {
	Temperature *int `json:"temperature"`
}
type CameraExposureReq struct {
	LowLightGain *float64 `json:"lowLightGain"`
}
type CameraRGBReq struct {
	Gain *float64 `json:"gain"`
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

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	_ = json.NewEncoder(w).Encode(v)
}

func (b *Bridge) cameraColors(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"status": "failed"})
		return
	}
	var req CameraColorsReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	payload := map[string]any{}
	if req.Brightness != nil {
		payload["brightness"] = clampInt(*req.Brightness, 0, 100)
	}
	if req.Contrast != nil {
		payload["contrast"] = clampInt(*req.Contrast, 0, 100)
	}
	if req.Saturation != nil {
		payload["saturation"] = clampInt(*req.Saturation, 0, 200)
	}
	if req.Hue != nil {
		payload["hue"] = clampInt(*req.Hue, -180, 180)
	}
	if len(payload) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	if err := b.client.Post("cv40:/0/camera/0/colors", payload, nil); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (b *Bridge) cameraVisuals(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"status": "failed"})
		return
	}
	var req CameraVisualsReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	payload := map[string]any{}
	if req.Zoom != nil {
		payload["zoom"] = fmt.Sprintf("%.2f", clampFloat(*req.Zoom, 1.0, 4.0))
	}
	if req.Sharpness != nil {
		payload["sharpness"] = fmt.Sprintf("%.2f", clampFloat(*req.Sharpness, 0.5, 4.0))
	}
	if len(payload) == 0 {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	if err := b.client.Post("cv40:/0/camera/0/visuals", payload, nil); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (b *Bridge) cameraWhite(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"status": "failed"})
		return
	}
	var req CameraWhiteReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.Temperature == nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	payload := map[string]any{"temperature": clampInt(*req.Temperature, 2000, 8000)}
	if err := b.client.Post("cv40:/0/camera/0/white", payload, nil); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (b *Bridge) cameraExposure(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"status": "failed"})
		return
	}
	var req CameraExposureReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.LowLightGain == nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	payload := map[string]any{"lowLightGain": fmt.Sprintf("%.2f", clampFloat(*req.LowLightGain, 0.0, 10.0))}
	if err := b.client.Post("cv40:/0/camera/0/exposure", payload, nil); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (b *Bridge) cameraRGB(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"status": "failed"})
		return
	}
	var req CameraRGBReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.Gain == nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	g := clampFloat(*req.Gain, 0.0, 10.0)
	payload := map[string]any{"rgb_gains": []string{fmt.Sprintf("%.2f", g), fmt.Sprintf("%.2f", g), fmt.Sprintf("%.2f", g)}}
	if err := b.client.Post("cv40:/0/camera/0", payload, nil); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"status": "failed"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{"status": "ok"})
}

func (b *Bridge) workersFile(w http.ResponseWriter, r *http.Request) {
	var req FileReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.Media == "" {
		req.Media = "video/mp4"
	}
	if req.Location == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	payload := map[string]any{
		"media":    req.Media,
		"location": req.Location,
	}
	err := b.client.Post("cv40:/0/camera/0/file", payload, nil)
	if err == nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	job := lt.RedirectLocation(err)
	if job == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(JobURLResp{JobURL: job})
}

func (b *Bridge) workersData(w http.ResponseWriter, r *http.Request) {
	var req DataReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.Media == "" {
		req.Media = "video/nv12"
	}
	payload := map[string]any{
		"media": req.Media,
	}
	if req.Source != "" {
		payload["source"] = req.Source
	}
	if req.Size[0] > 0 && req.Size[1] > 0 {
		payload["size"] = req.Size
	}
	if req.Framerate > 0 {
		payload["framerate"] = req.Framerate
	}
	err := b.client.Post("cv40:/0/camera/0/data", payload, nil)
	if err == nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	job := lt.RedirectLocation(err)
	if job == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(JobURLResp{JobURL: job})
}

func (b *Bridge) jobsStart(w http.ResponseWriter, r *http.Request) {
	var req JobReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.JobURL == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if e := b.client.Post(req.JobURL+"/start", nil, nil); e != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(OkResp{Ok: true})
}

func (b *Bridge) jobsPause(w http.ResponseWriter, r *http.Request) {
	var req JobReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.JobURL == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if e := b.client.Post(req.JobURL+"/pause", nil, nil); e != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(OkResp{Ok: true})
}

func (b *Bridge) jobsStop(w http.ResponseWriter, r *http.Request) {
	var req JobReq
	_ = json.NewDecoder(r.Body).Decode(&req)
	if req.JobURL == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if e := b.client.Post(req.JobURL+"/stop", nil, nil); e != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(OkResp{Ok: true})
}

func (b *Bridge) jobsState(w http.ResponseWriter, r *http.Request) {
	job := r.URL.Query().Get("jobUrl")
	if job == "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	var wkr lt.Worker
	if e := b.client.Get(job, &wkr); e != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	_ = json.NewEncoder(w).Encode(wkr)
}

func main() {
	var b Bridge
	defer b.client.Close()
	mux := http.NewServeMux()
	mux.HandleFunc("/workers/file", b.workersFile)
	mux.HandleFunc("/workers/data", b.workersData)
	mux.HandleFunc("/jobs/start", b.jobsStart)
	mux.HandleFunc("/jobs/pause", b.jobsPause)
	mux.HandleFunc("/jobs/stop", b.jobsStop)
	mux.HandleFunc("/jobs/state", b.jobsState)
	mux.HandleFunc("/api/camera/colors", b.cameraColors)
	mux.HandleFunc("/api/camera/visuals", b.cameraVisuals)
	mux.HandleFunc("/api/camera/white", b.cameraWhite)
	mux.HandleFunc("/api/camera/exposure", b.cameraExposure)
	mux.HandleFunc("/api/camera/rgb", b.cameraRGB)
	s := &http.Server{
		Addr:    "127.0.0.1:8083",
		Handler: mux,
	}
	log.Fatal(s.ListenAndServe())
}
