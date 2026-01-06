package main

import (
    "bufio"
    "encoding/json"
    "errors"
    "fmt"
    "log"
    "os"
    "path/filepath"
    "strings"
    "time"

    "golang.org/x/term"

    lt "lt/client/go"
)

func main() {
    var client lt.Client
    defer client.Close()

    sourceURL := "cv40:/0/camera/0"

    saveDir := `C:\ProgramData\Enciris\Videos`
    _ = os.MkdirAll(saveDir, 0755)

    payload := map[string]any{
        "media":    "video/mp4",
        "location": saveDir,
    }

    err := client.Post(sourceURL+"/file", payload, nil)

    if !errors.Is(err, lt.ErrRedirect) {
        log.Fatal("worker creation failed (no redirect): ", err)
    }
    workerURL := lt.RedirectLocation(err)
    fmt.Println("WORKER URL:", workerURL)

    if e := client.Post(workerURL+"/start", nil, nil); e != nil {
        log.Fatal("start failed:", e)
    }
    fmt.Println("started (space=pause/resume, q=stop)")

    state, err := term.MakeRaw(int(os.Stdin.Fd()))
    if err != nil {
        log.Fatal(err)
    }
    defer term.Restore(int(os.Stdin.Fd()), state)

    events := make(chan byte, 8)
    go func() {
        r := bufio.NewReader(os.Stdin)
        for {
            c, e := r.ReadByte()
            if e != nil {
                log.Fatal(e)
            }
            events <- c
        }
    }()

    paused := false
    ticker := time.NewTicker(200 * time.Millisecond)
    defer ticker.Stop()

    for {
        select {
        case c := <-events:
            switch c {
            case 0x03:
                fmt.Println("\nexit")
                return
            case '\r', '\n', 0x00:
                continue
            case ' ':
                if paused {
                    if e := client.Post(workerURL+"/start", nil, nil); e != nil {
                        log.Fatal("resume failed:", e)
                    }
                    paused = false
                    fmt.Println("\nresumed")
                } else {
                    if e := client.Post(workerURL+"/pause", nil, nil); e != nil {
                        log.Fatal("pause failed:", e)
                    }
                    paused = true
                    fmt.Println("\npaused")
                }
            case 'q':
                fmt.Println("\nstopping...")
                if e := client.Post(workerURL+"/stop", nil, nil); e != nil {
                    log.Fatal("stop failed:", e)
                }

                deadline := time.Now().Add(20 * time.Second)
                for time.Now().Before(deadline) {
                    var w lt.Worker
                    if e := client.Get(workerURL, &w); e != nil {
                        log.Fatal("poll failed:", e)
                    }
                    if strings.EqualFold(w.Status, "completed") {
                        fmt.Printf("COMPLETED: status=%s name=%s location=%s length=%d\n", w.Status, w.Name, w.Location, w.Length)
                        if w.Location != "" && w.Name != "" {
                            fmt.Println("FILE:", filepath.Join(w.Location, w.Name))
                        }
                        return
                    }
                    time.Sleep(250 * time.Millisecond)
                }
                fmt.Println("stop sent, but did not reach completed in time")
                return
            default:
                continue
            }

        case <-ticker.C:
            var w lt.Worker
            if e := client.Get(workerURL, &w); e != nil {
                log.Fatal(e)
            }
            for _, p := range w.Packets {
                head := strings.Split(p.Media, "/")[0]
                if head == "video" {
                    var meta lt.VideoMetadata
                    _ = json.Unmarshal(p.Meta, &meta)
                    fmt.Printf("\r%s %s %dx%d %d bytes", sourceURL, w.Name, meta.Size[0], meta.Size[1], w.Length)
                }
                _ = p.Close()
            }
        }
    }
}

