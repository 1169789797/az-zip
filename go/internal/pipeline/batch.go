package pipeline

import (
	"os"
	"path/filepath"
	"sort"
	"strings"
)

type Group struct {
	Label    string
	DataPath string
	Mp4Paths []string // 若平铺配对则显式指定两个文件
}

type ScanResult struct {
	Groups  []Group
	Skipped []string
}

func GetMp4PairKey(name string) string {
	lower := strings.ToLower(name)
	if strings.HasSuffix(lower, "..mp4") {
		return strings.TrimRight(name[:len(name)-5], ".")
	}
	base := strings.TrimSuffix(name, filepath.Ext(name))
	return strings.TrimRight(base, ".")
}

func validPair(files []string) bool {
	var small, large int
	for _, f := range files {
		if strings.HasSuffix(strings.ToLower(filepath.Base(f)), "..mp4") {
			small++
		} else {
			large++
		}
	}
	return small == 1 && large == 1
}

// ScanBatchGroups 扫描输入目录：子文件夹 + 根目录平铺配对。
func ScanBatchGroups(dataRoot string) (ScanResult, error) {
	var res ScanResult

	entries, err := os.ReadDir(dataRoot)
	if err != nil {
		return res, err
	}

	for _, e := range entries {
		if !e.IsDir() {
			continue
		}
		sub := filepath.Join(dataRoot, e.Name())
		mp4s, err := listMp4(sub)
		if err != nil {
			return res, err
		}
		switch len(mp4s) {
		case 2:
			if validPair(mp4s) {
				res.Groups = append(res.Groups, Group{Label: e.Name(), DataPath: sub})
			} else {
				msg := "子文件夹 '" + e.Name() + "'：需要 1 个 xx.mp4 + 1 个 xx..mp4"
				res.Skipped = append(res.Skipped, msg)
			}
		case 0:
		default:
			res.Skipped = append(res.Skipped, "子文件夹 '"+e.Name()+"'：需要恰好 2 个 .mp4")
		}
	}

	var rootMp4 []string
	for _, e := range entries {
		if e.IsDir() {
			continue
		}
		if strings.HasSuffix(strings.ToLower(e.Name()), ".mp4") {
			rootMp4 = append(rootMp4, filepath.Join(dataRoot, e.Name()))
		}
	}
	if len(rootMp4) == 0 {
		return res, nil
	}

	byKey := map[string][]string{}
	for _, p := range rootMp4 {
		k := GetMp4PairKey(filepath.Base(p))
		byKey[k] = append(byKey[k], p)
	}
	keys := make([]string, 0, len(byKey))
	for k := range byKey {
		keys = append(keys, k)
	}
	sort.Strings(keys)

	for _, k := range keys {
		files := byKey[k]
		sort.Slice(files, func(i, j int) bool {
			si, _ := fileSize(files[i])
			sj, _ := fileSize(files[j])
			return si > sj
		})
		switch len(files) {
		case 2:
			if !validPair(files) {
				res.Skipped = append(res.Skipped, "配对 '"+k+"'：需要 1 个 xx.mp4 + 1 个 xx..mp4")
				continue
			}
			res.Groups = append(res.Groups, Group{
				Label:    k,
				DataPath: dataRoot,
				Mp4Paths: files,
			})
		case 1:
			res.Skipped = append(res.Skipped, "未配对(仅 1 个): "+filepath.Base(files[0]))
		default:
			res.Skipped = append(res.Skipped, "配对 '"+k+"'：需要恰好 2 个 .mp4")
		}
	}
	return res, nil
}

func listMp4(dir string) ([]string, error) {
	entries, err := os.ReadDir(dir)
	if err != nil {
		return nil, err
	}
	var out []string
	for _, e := range entries {
		if !e.IsDir() && strings.HasSuffix(strings.ToLower(e.Name()), ".mp4") {
			out = append(out, filepath.Join(dir, e.Name()))
		}
	}
	return out, nil
}

func fileSize(path string) (int64, error) {
	st, err := os.Stat(path)
	if err != nil {
		return 0, err
	}
	return st.Size(), nil
}