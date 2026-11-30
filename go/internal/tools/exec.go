package tools

import (
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func Run7z(sevenZip string, args ...string) error {
	fmt.Println(">> 7z", strings.Join(args, " "))
	cmd := exec.Command(sevenZip, args...)
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("7z failed: %w", err)
	}
	return nil
}

func RunLz4(lz4 string, workDir string, args ...string) error {
	fmt.Println(">> lz4", strings.Join(args, " "))
	cmd := exec.Command(lz4, args...)
	cmd.Dir = workDir
	cmd.Stdout = os.Stdout
	cmd.Stderr = os.Stderr
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("lz4 failed: %w", err)
	}
	return nil
}

func CopyFile(src, dst string) error {
	in, err := os.Open(src)
	if err != nil {
		return err
	}
	defer in.Close()
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		return err
	}
	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()
	_, err = out.ReadFrom(in)
	return err
}

func RemoveAllSafe(path string) error {
	if path == "" {
		return nil
	}
	return os.RemoveAll(path)
}

func EnsureDir(path string) error {
	return os.MkdirAll(path, 0o755)
}

func ListFiles(dir string) ([]string, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	var files []string
	for _, e := range entries {
		if !e.IsDir() {
			files = append(files, filepath.Join(dir, e.Name()))
		}
	}
	return files, nil
}

func ListEntries(dir string) ([]os.DirEntry, error) {
	return os.ReadDir(dir)
}