package config

import (
	"bufio"
	"fmt"
	"os"
	"path/filepath"
	"strings"
)

// Config 由 config.txt 提供（路径相对 config 文件所在目录）。
type Config struct {
	Input    string
	Output   string
	Pipeline string // 3step | 5step
	Batch    bool
	Password string
	SevenZip string
	Lz4      string
	WorkRoot string
}

// Resolved 带绝对路径解析。
type Resolved struct {
	Config
	baseAbs string
}

// Defaults 返回与仓库布局一致的默认值。
func Defaults(baseDir string) Resolved {
	return Resolved{
		Config: Config{
			Input:    "data",
			Output:   "out",
			Pipeline: "3step",
			Batch:    true,
			Password: "小心肝",
			SevenZip: `7-Zip\7z.exe`,
			Lz4:      `lz4_win64_v1_9_4\lz4.exe`,
			WorkRoot: ".",
		},
		baseAbs: filepath.Clean(baseDir),
	}
}

func (c *Resolved) BaseDir() string { return c.baseAbs }

func (c *Resolved) abs(relOrAbs string) string {
	if relOrAbs == "" {
		return ""
	}
	if filepath.IsAbs(relOrAbs) {
		return filepath.Clean(relOrAbs)
	}
	return filepath.Clean(filepath.Join(c.baseAbs, relOrAbs))
}

func (c *Resolved) InputDir() string     { return c.abs(c.Input) }
func (c *Resolved) OutputDir() string    { return c.abs(c.Output) }
func (c *Resolved) WorkDir() string      { return c.abs(c.WorkRoot) }
func (c *Resolved) SevenZipExe() string  { return c.abs(c.SevenZip) }
func (c *Resolved) Lz4Exe() string       { return c.abs(c.Lz4) }

func (c *Resolved) ThreeStep() bool {
	p := strings.ToLower(strings.TrimSpace(c.Pipeline))
	return p == "3" || p == "3step" || p == "short"
}

// Load 读取 config.txt；baseDir 为相对路径的基准（通常为项目根）。
func Load(configPath, baseDir string) (*Resolved, error) {
	r := Defaults(baseDir)
	if configPath == "" {
		return &r, nil
	}

	f, err := os.Open(configPath)
	if err != nil {
		return nil, err
	}
	defer f.Close()

	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") || strings.HasPrefix(line, ";") {
			continue
		}
		i := strings.IndexAny(line, "=:")
		if i < 0 {
			continue
		}
		key := strings.ToLower(strings.TrimSpace(line[:i]))
		val := strings.TrimSpace(line[i+1:])
		switch key {
		case "input", "data", "data_dir", "indir":
			r.Input = val
		case "output", "out", "out_dir", "outdir":
			r.Output = val
		case "pipeline", "mode":
			r.Pipeline = val
		case "batch":
			r.Batch = parseBool(val, true)
		case "password", "pwd":
			r.Password = val
		case "seven_zip", "7z", "sevenzip":
			r.SevenZip = val
		case "lz4":
			r.Lz4 = val
		case "work", "work_dir", "workroot":
			r.WorkRoot = val
		}
	}
	if err := sc.Err(); err != nil {
		return nil, err
	}
	return &r, nil
}

func parseBool(s string, def bool) bool {
	switch strings.ToLower(strings.TrimSpace(s)) {
	case "1", "true", "yes", "y", "on":
		return true
	case "0", "false", "no", "n", "off":
		return false
	default:
		return def
	}
}

// FindConfigPath 在 projectRoot 查找 config.txt。
func FindConfigPath(projectRoot string) string {
	p := filepath.Join(projectRoot, "config.txt")
	if _, err := os.Stat(p); err == nil {
		return p
	}
	return ""
}

// ResolveProjectRoot 由 exe 位置推断项目根（exe 在 bin\ 时取上级）。
func ResolveProjectRoot(exePath string) string {
	dir := filepath.Dir(exePath)
	if strings.EqualFold(filepath.Base(dir), "bin") {
		return filepath.Dir(dir)
	}
	return dir
}

func (c *Resolved) Validate() error {
	if c.Input == "" || c.Output == "" {
		return fmt.Errorf("config: input and output are required")
	}
	if _, err := os.Stat(c.InputDir()); err != nil {
		return fmt.Errorf("input dir not found: %s", c.InputDir())
	}
	if _, err := os.Stat(c.SevenZipExe()); err != nil {
		return fmt.Errorf("7z.exe not found: %s", c.SevenZipExe())
	}
	if !c.ThreeStep() {
		if _, err := os.Stat(c.Lz4Exe()); err != nil {
			return fmt.Errorf("lz4.exe not found (5-step): %s", c.Lz4Exe())
		}
	}
	return nil
}