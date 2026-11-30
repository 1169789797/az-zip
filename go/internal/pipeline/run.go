package pipeline

import (
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"

	"az-zip/internal/tools"
)

type Env struct {
	SevenZip  string
	Lz4       string
	Password  string
	OutDir    string
	WorkRoot  string
	ThreeStep bool
}

type GroupResult struct {
	BaseName    string
	FinalOutDir string
}

func resolveMp4Pair(dataDir string, explicit []string) ([]string, string, error) {
	var files []string
	if len(explicit) == 2 {
		files = append([]string{}, explicit...)
	} else {
		mp4s, err := listMp4(dataDir)
		if err != nil {
			return nil, "", err
		}
		if len(mp4s) != 2 {
			return nil, "", fmt.Errorf("expected exactly 2 .mp4, found %d", len(mp4s))
		}
		files = mp4s
	}
	sort.Slice(files, func(i, j int) bool {
		si, _ := fileSize(files[i])
		sj, _ := fileSize(files[j])
		return si > sj
	})
	baseName := strings.TrimRight(strings.TrimSuffix(filepath.Base(files[0]), filepath.Ext(files[0])), ".")
	return files, baseName, nil
}

func step(title string) {
	fmt.Println()
	fmt.Println("==========================================")
	fmt.Println(" ", title)
	fmt.Println("==========================================")
}

// RunGroup 处理一组 mp4（3 步或 5 步）。
func RunGroup(env Env, dataDir, workDir, label string, explicitMp4 []string) (GroupResult, error) {
	prefix := ""
	if label != "" {
		prefix = "[" + label + "] "
	}
	mp4s, baseName, err := resolveMp4Pair(dataDir, explicitMp4)
	if err != nil {
		return GroupResult{}, err
	}

	step(prefix + "Step 1: Copy mp4 -> ASCII 7z volumes")
	if err := tools.EnsureDir(workDir); err != nil {
		return GroupResult{}, err
	}
	safe001 := filepath.Join(workDir, "v.7z.001")
	safe002 := filepath.Join(workDir, "v.7z.002")
	if err := tools.CopyFile(mp4s[0], safe001); err != nil {
		return GroupResult{}, err
	}
	if err := tools.CopyFile(mp4s[1], safe002); err != nil {
		return GroupResult{}, err
	}

	step(prefix + "Step 2: Extract 7z volumes -> inner payload")
	step2 := filepath.Join(workDir, "s2")
	if err := tools.EnsureDir(step2); err != nil {
		return GroupResult{}, err
	}
	if err := tools.Run7z(env.SevenZip, "x", safe001, "-o"+step2, "-p"+env.Password, "-y"); err != nil {
		return GroupResult{}, err
	}
	inner, err := pickStep2File(step2)
	if err != nil {
		return GroupResult{}, err
	}

	step3 := filepath.Join(workDir, "s3")
	if err := tools.EnsureDir(step3); err != nil {
		return GroupResult{}, err
	}
	if env.ThreeStep {
		step(prefix + "Step 3: inner payload -> ZIP -> extract image folders to out")
	} else {
		step(prefix + "Step 3: PDF -> ZIP -> extract video")
	}
	aZip := filepath.Join(step3, "a.zip")
	if err := tools.CopyFile(inner, aZip); err != nil {
		return GroupResult{}, err
	}
	if err := tools.Run7z(env.SevenZip, "x", aZip, "-o"+step3, "-p"+env.Password, "-y"); err != nil {
		return GroupResult{}, err
	}

	finalOut := filepath.Join(env.OutDir, baseName)
	if env.ThreeStep {
		if err := publishThreeStep(step3, finalOut); err != nil {
			return GroupResult{}, err
		}
		done(baseName, finalOut)
		return GroupResult{BaseName: baseName, FinalOutDir: finalOut}, nil
	}

	video, err := pickStep3Video(step3)
	if err != nil {
		return GroupResult{}, err
	}

	step(prefix + "Step 4: Video -> LZ4 -> decompress")
	step4 := filepath.Join(workDir, "s4")
	if err := tools.EnsureDir(step4); err != nil {
		return GroupResult{}, err
	}
	blz4 := filepath.Join(step4, "b.lz4")
	if err := tools.CopyFile(video, blz4); err != nil {
		return GroupResult{}, err
	}
	if err := tools.RunLz4(env.Lz4, step4, "-d", blz4); err != nil {
		return GroupResult{}, err
	}
	lz4Out, err := pickLz4Output(step4)
	if err != nil {
		return GroupResult{}, err
	}

	step(prefix + "Step 5: LZ4 output -> ZIP -> extract to out")
	step5 := filepath.Join(workDir, "s5")
	if err := tools.EnsureDir(step5); err != nil {
		return GroupResult{}, err
	}
	cZip := filepath.Join(step5, "c.zip")
	if err := tools.CopyFile(lz4Out, cZip); err != nil {
		return GroupResult{}, err
	}
	extractTmp := filepath.Join(workDir, "result_tmp")
	_ = tools.RemoveAllSafe(extractTmp)
	if err := tools.EnsureDir(extractTmp); err != nil {
		return GroupResult{}, err
	}
	if err := tools.Run7z(env.SevenZip, "x", cZip, "-o"+extractTmp, "-p"+env.Password, "-y"); err != nil {
		return GroupResult{}, err
	}
	_ = tools.RemoveAllSafe(finalOut)
	if err := os.MkdirAll(filepath.Dir(finalOut), 0o755); err != nil {
		return GroupResult{}, err
	}
	if err := os.Rename(extractTmp, finalOut); err != nil {
		return GroupResult{}, err
	}
	done(baseName, finalOut)
	return GroupResult{BaseName: baseName, FinalOutDir: finalOut}, nil
}

func pickStep2File(dir string) (string, error) {
	files, err := tools.ListFiles(dir)
	if err != nil {
		return "", err
	}
	if len(files) == 0 {
		return "", fmt.Errorf("no file extracted in step 2")
	}
	var pdf string
	var largest string
	var largestSize int64
	for _, f := range files {
		if strings.EqualFold(filepath.Ext(f), ".pdf") {
			pdf = f
		}
		sz, _ := fileSize(f)
		if sz > largestSize {
			largestSize = sz
			largest = f
		}
	}
	if pdf != "" {
		return pdf, nil
	}
	return largest, nil
}

func pickStep3Video(dir string) (string, error) {
	files, err := tools.ListFiles(dir)
	if err != nil {
		return "", err
	}
	for _, f := range files {
		if filepath.Base(f) != "a.zip" {
			return f, nil
		}
	}
	return "", fmt.Errorf("no video in step 3 (try pipeline=3step)")
}

func pickLz4Output(dir string) (string, error) {
	files, err := tools.ListFiles(dir)
	if err != nil {
		return "", err
	}
	for _, f := range files {
		if filepath.Base(f) != "b.lz4" {
			return f, nil
		}
	}
	return "", fmt.Errorf("no lz4 output in step 4")
}

func publishThreeStep(step3Dir, finalOut string) error {
	entries, err := os.ReadDir(step3Dir)
	if err != nil {
		return err
	}
	var items []string
	for _, e := range entries {
		if e.Name() == "a.zip" {
			continue
		}
		items = append(items, filepath.Join(step3Dir, e.Name()))
	}
	if len(items) == 0 {
		return fmt.Errorf("no content extracted in step 3")
	}
	_ = tools.RemoveAllSafe(finalOut)
	if err := tools.EnsureDir(finalOut); err != nil {
		return err
	}
	for _, src := range items {
		dst := filepath.Join(finalOut, filepath.Base(src))
		if err := os.Rename(src, dst); err != nil {
			return err
		}
		fmt.Println("Moved to out:", filepath.Base(src))
	}
	return nil
}

func done(baseName, finalOut string) {
	fmt.Println()
	fmt.Println("==========================================")
	fmt.Println("  ALL DONE!")
	fmt.Println("==========================================")
	fmt.Println("Base name:", baseName)
	fmt.Println("Final output:", finalOut)
}

// RunBatch 串行批量。
func RunBatch(env Env, dataRoot string) (reportPath string, failCount int, err error) {
	scan, err := ScanBatchGroups(dataRoot)
	if err != nil {
		return "", 0, err
	}
	if len(scan.Groups) == 0 {
		return "", 0, fmt.Errorf("no batch groups under %s", dataRoot)
	}
	if err := tools.EnsureDir(env.OutDir); err != nil {
		return "", 0, err
	}

	stamp := time.Now().Format("20060102_150405")
	reportPath = filepath.Join(env.OutDir, "batch_done_"+stamp+".txt")
	var lines []string
	pipeName := "5-step"
	if env.ThreeStep {
		pipeName = "3-step"
	}
	lines = append(lines,
		"批量解压报告 ("+pipeName+")",
		"开始: "+time.Now().Format("2006-01-02 15:04:05"),
		"数据目录: "+dataRoot,
		"输出目录: "+env.OutDir,
		fmt.Sprintf("待处理 %d 组（data 平铺自动配对）", len(scan.Groups)),
	)
	if len(scan.Skipped) > 0 {
		lines = append(lines, fmt.Sprintf("已跳过 %d 项", len(scan.Skipped)), "", "-------- 已跳过 --------")
		for _, s := range scan.Skipped {
			lines = append(lines, "  - "+s)
		}
		lines = append(lines, "")
	}

	var okSummary []string
	var failLines []string

	step("Batch: " + fmt.Sprint(len(scan.Groups)) + " group(s)")
	for i, g := range scan.Groups {
		fmt.Printf("\n========== Batch %d / %d: %s ==========\n", i+1, len(scan.Groups), g.Label)
		workName := fmt.Sprintf("work_%s_%s", time.Now().Format("20060102_150405"), sanitizeFileName(g.Label))
		workDir := filepath.Join(env.WorkRoot, workName)
		if err := tools.EnsureDir(workDir); err != nil {
			failCount++
			fl := fmt.Sprintf("[失败] %s | %v", g.Label, err)
			failLines = append(failLines, fl)
			lines = append(lines, fl)
			continue
		}
		fmt.Println("Work dir:", workDir)
		res, runErr := RunGroup(env, g.DataPath, workDir, g.Label, g.Mp4Paths)
		if runErr != nil {
			failCount++
			fmt.Println("[FAIL]", g.Label+":", runErr)
			fl := fmt.Sprintf("[失败] %s | %v | 保留: %s", g.Label, runErr, workDir)
			failLines = append(failLines, fl)
			lines = append(lines, fl)
			continue
		}
		if err := tools.RemoveAllSafe(workDir); err == nil {
			fmt.Println("Cleaned temp work dir:", workDir)
		}
		line := fmt.Sprintf("[成功] %s | 输出名: %s | 路径: %s", g.Label, res.BaseName, res.FinalOutDir)
		lines = append(lines, line)
		okSummary = append(okSummary, g.Label+" -> "+res.BaseName)
	}

	lines = append(lines, "", "-------- 已完成 ("+fmt.Sprint(len(okSummary))+") --------")
	if len(okSummary) == 0 {
		lines = append(lines, "(无)")
	} else {
		for _, s := range okSummary {
			lines = append(lines, "  - "+s)
		}
	}
	lines = append(lines, "", "-------- 失败 ("+fmt.Sprint(failCount)+") --------")
	if failCount == 0 {
		lines = append(lines, "(无)")
	} else {
		for _, fl := range failLines {
			lines = append(lines, "  - "+fl)
		}
	}
	lines = append(lines, "", "结束: "+time.Now().Format("2006-01-02 15:04:05"))

	if err := writeUTF8BOM(reportPath, lines); err != nil {
		return reportPath, failCount, err
	}
	fmt.Println("\nBatch report:", reportPath)
	fmt.Printf("Succeeded: %d | Failed: %d\n", len(okSummary), failCount)
	if failCount > 0 {
		return reportPath, failCount, fmt.Errorf("%d group(s) failed", failCount)
	}
	return reportPath, 0, nil
}

func sanitizeFileName(s string) string {
	repl := strings.NewReplacer("<", "_", ">", "_", ":", "_", `"`, "_", "/", "_", `\`, "_", "|", "_", "?", "_", "*", "_")
	return repl.Replace(s)
}

func writeUTF8BOM(path string, lines []string) error {
	f, err := os.Create(path)
	if err != nil {
		return err
	}
	defer f.Close()
	if _, err := f.Write([]byte{0xEF, 0xBB, 0xBF}); err != nil {
		return err
	}
	for _, line := range lines {
		if _, err := f.WriteString(line + "\r\n"); err != nil {
			return err
		}
	}
	return nil
}