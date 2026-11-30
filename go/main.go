package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"time"

	"az-zip/internal/config"
	"az-zip/internal/pipeline"
	"az-zip/internal/tools"
)

func main() {
	configFlag := flag.String("config", "", "config.txt path (default: <project>/config.txt)")
	flag.Parse()

	exe, err := os.Executable()
	if err != nil {
		fatal(err)
	}
	projectRoot := config.ResolveProjectRoot(exe)

	cfgPath := *configFlag
	if cfgPath == "" {
		cfgPath = config.FindConfigPath(projectRoot)
	}
	if cfgPath == "" {
		fatal(fmt.Errorf("config.txt not found under %s (use -config)", projectRoot))
	}
	baseDir := filepath.Dir(cfgPath)

	cfg, err := config.Load(cfgPath, baseDir)
	if err != nil {
		fatal(err)
	}
	if err := cfg.Validate(); err != nil {
		fatal(err)
	}

	env := pipeline.Env{
		SevenZip:  cfg.SevenZipExe(),
		Lz4:       cfg.Lz4Exe(),
		Password:  cfg.Password,
		OutDir:    cfg.OutputDir(),
		WorkRoot:  cfg.WorkDir(),
		ThreeStep: cfg.ThreeStep(),
	}

	mode := "5-step"
	if env.ThreeStep {
		mode = "3-step"
	}
	fmt.Println("az-zip (Go) |", mode, "| batch=", cfg.Batch)
	fmt.Println("Config:", cfgPath)
	fmt.Println("Input:", cfg.InputDir())
	fmt.Println("Output:", env.OutDir)

	if cfg.Batch {
		_, fail, err := pipeline.RunBatch(env, cfg.InputDir())
		if err != nil {
			if fail > 0 {
				os.Exit(1)
			}
			fatal(err)
		}
		return
	}

	work := filepath.Join(env.WorkRoot, "work_"+time.Now().Format("20060102_150405"))
	if err := tools.EnsureDir(work); err != nil {
		fatal(err)
	}
	fmt.Println("Work dir:", work)
	_, err = pipeline.RunGroup(env, cfg.InputDir(), work, "", nil)
	if err != nil {
		fmt.Println("Work dir kept:", work)
		fatal(err)
	}
	if err := tools.RemoveAllSafe(work); err == nil {
		fmt.Println("Cleaned temp work dir:", work)
	}
}

func fatal(err error) {
	fmt.Fprintln(os.Stderr, "[ERROR]", err)
	os.Exit(1)
}