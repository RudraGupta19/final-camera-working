package main

import (
	"errors"
	"fmt"
	"os/exec"
	"syscall"
	"time"

	"golang.org/x/sys/windows"
)

func startProcessNewGroup(cmd *exec.Cmd) error {
	cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: syscall.CREATE_NEW_PROCESS_GROUP}
	return cmd.Start()
}

// Windows-only graceful stop for ecurl rec
func stopRecProcess(pid int, wait time.Duration) error {
	_ = windows.GenerateConsoleCtrlEvent(windows.CTRL_BREAK_EVENT, uint32(pid))

	deadline := time.Now().Add(wait)
	for time.Now().Before(deadline) {
		h, err := windows.OpenProcess(windows.PROCESS_QUERY_LIMITED_INFORMATION, false, uint32(pid))
		if err != nil {
			return nil
		}
		_ = windows.CloseHandle(h)
		time.Sleep(150 * time.Millisecond)
	}

	if err := exec.Command("taskkill", "/PID", fmt.Sprintf("%d", pid), "/T").Run(); err == nil {
		return nil
	}
	_ = exec.Command("taskkill", "/F", "/PID", fmt.Sprintf("%d", pid), "/T").Run()
	return errors.New("rec process did not stop gracefully; forced kill applied")
}
