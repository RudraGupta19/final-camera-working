package main

import (
	"encoding/json"
	"fmt"
	"strconv"
	"time"
)

type Overlay struct {
	CV40        *CV40
	HdmiOutPath string
	CanvasID    int
	Framerate   float64

	inited bool
	w      int
	h      int
}

type hdmiOutInfo struct {
	Overlay     string `json:"overlay"`
	OverlayMode string `json:"overlayMode"`
	Video       struct {
		Size []int `json:"size"`
	} `json:"video"`
}

func (o *Overlay) canvasPath() string { return fmt.Sprintf("canvas/%d", o.CanvasID) }
func (o *Overlay) canvasURL() string  { return fmt.Sprintf("cv40:/%s", o.canvasPath()) }

func (o *Overlay) Attach() error {
	_, err := o.CV40.Run(2*time.Second,
		"post", o.HdmiOutPath,
		"-d", "overlayMode=performance",
		"-d", fmt.Sprintf("overlay=%s", o.canvasPath()),
	)
	if err != nil {
		o.CV40.Events.Log("overlay_attach_failed", map[string]any{"error": err.Error()})
		return err
	}
	o.CV40.Events.Log("overlay_attached", map[string]any{"overlay": o.canvasPath()})
	return nil
}

func (o *Overlay) Detach() error {
	_, err := o.CV40.Run(2*time.Second,
		"post", o.HdmiOutPath,
		"-d", "overlayMode=performance",
		"-d", "overlay=none",
	)
	if err != nil {
		o.CV40.Events.Log("overlay_detach_failed", map[string]any{"error": err.Error()})
		return err
	}
	o.CV40.Events.Log("overlay_detached", map[string]any{"overlay": "none"})
	return nil
}

func (o *Overlay) ensureBoot() error {
	res, err := o.CV40.Run(2*time.Second, "get", o.HdmiOutPath)
	if err != nil {
		o.CV40.Events.Log("overlay_probe_failed", map[string]any{"error": err.Error()})
		return err
	}

	var info hdmiOutInfo
	if err := json.Unmarshal([]byte(res.Stdout), &info); err != nil {
		o.CV40.Events.Log("overlay_probe_parse_failed", map[string]any{"error": err.Error(), "raw": res.Stdout})
		return err
	}
	if len(info.Video.Size) >= 2 {
		o.w = info.Video.Size[0]
		o.h = info.Video.Size[1]
	}
	if o.w <= 0 || o.h <= 0 {
		o.w = 3840
		o.h = 2160
	}
	o.CV40.Events.Log("overlay_probe", map[string]any{"w": o.w, "h": o.h, "overlay": info.Overlay, "overlayMode": info.OverlayMode})

	if !o.inited {
		_, err := o.CV40.Run(3*time.Second,
			"post", fmt.Sprintf("%s/init", o.canvasURL()),
			"-d", fmt.Sprintf("size=%d,%d", o.w, o.h),
			"-d", fmt.Sprintf("framerate=%s", strconv.FormatFloat(o.Framerate, 'f', -1, 64)),
			"-d", "color=0,0,0,0",
		)
		if err != nil {
			o.CV40.Events.Log("overlay_init_failed", map[string]any{"error": err.Error()})
			return err
		}
		o.inited = true
		o.CV40.Events.Log("overlay_canvas_inited", map[string]any{"canvas": o.canvasPath(), "w": o.w, "h": o.h})
	}
	return nil
}

func (o *Overlay) Clear() {
	_, _ = o.CV40.Run(2*time.Second,
		"post", fmt.Sprintf("%s/op", o.canvasURL()),
		"-d", "op=clear",
		"-d", "color=0,0,0,0",
	)
	o.CV40.Events.Log("overlay_cleared", nil)
}

func (o *Overlay) ShowREC() {
	o.Clear()
	_, _ = o.CV40.Run(2*time.Second,
		"post", fmt.Sprintf("%s/ellipse", o.canvasURL()),
		"-d", "position=48,48",
		"-d", "size=24,24",
		"-d", "fill=255,0,0,255",
		"-d", "color=255,0,0,255",
	)

	_, _ = o.CV40.Run(2*time.Second,
		"post", fmt.Sprintf("%s/text", o.canvasURL()),
		"-d", "text=REC",
		"-d", "position=80,24",
		"-d", "size=300,120",
		"-d", "align=top-left",
		"-d", "fontSize=42",
		"-d", "color=255,0,0,255",
		"-d", "bold=true",
	)
	o.CV40.Events.Log("overlay_rec_on", map[string]any{"pos": "top-left"})
}

func (o *Overlay) ShowStoppedToast() {
	o.Clear()
	x := o.w - 650
	y := o.h - 160
	if x < 0 {
		x = 0
	}
	if y < 0 {
		y = 0
	}
	_, _ = o.CV40.Run(2*time.Second,
		"post", fmt.Sprintf("%s/text", o.canvasURL()),
		"-d", "text=Recording stopped",
		"-d", fmt.Sprintf("position=%d,%d", x, y),
		"-d", "size=600,140",
		"-d", "align=top-left",
		"-d", "fontSize=48",
		"-d", "color=255,255,255,255",
		"-d", "bold=true",
	)
	o.CV40.Events.Log("overlay_stop_toast", map[string]any{"pos": "bottom-right"})
	time.Sleep(1500 * time.Millisecond)
	o.Clear()
}
