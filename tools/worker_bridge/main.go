package main

import (
	"encoding/json"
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
	s := &http.Server{
		Addr:    "127.0.0.1:8083",
		Handler: mux,
	}
	log.Fatal(s.ListenAndServe())
}
