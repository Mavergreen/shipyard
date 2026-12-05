package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"strings"
	"unicode/utf8"
)

type managerConfig struct {
	Type                 string   `json:"customType"`
	Enabled              *bool    `json:"enabled"`
	Paths                []string `json:"managerFilePatterns"`
	MatchStrings         []string `json:"matchStrings"`
	Strategy             string   `json:"matchStringsStrategy"`
	CurrentValueTemplate string   `json:"currentValueTemplate"`
	VersioningTemplate   string   `json:"versioningTemplate"`
	DepNameTemplate      string   `json:"depNameTemplate"`
}

type pathPattern struct {
	negative bool
	match    *regexp.Regexp
}

type pinManager struct {
	managerConfig
	paths   []pathPattern
	matches []*regexp.Regexp
}

var suffix = regexp.MustCompile(`-mavericks\.([0-9]+)$`)
var digest = regexp.MustCompile(`^[0-9a-f]{64}$`)
var decimal = regexp.MustCompile(`^[0-9]+$`)
var controls = strings.NewReplacer("%25", "%", "%09", "\t", "%0A", "\n", "%0D", "\r")

// Use only the Renovate glob forms whose file matching can be reproduced here.
func globPattern(value string) (string, error) {
	if value == "*" {
		return "(?s)^.*$", nil
	}
	if value == "" || strings.ContainsAny(value, "[]{}!@()+\\\r\n\t") {
		return "", fmt.Errorf("unsupported managerFilePatterns glob %q", value)
	}
	parts := strings.Split(value, "/")
	var expression strings.Builder
	expression.WriteString("(?i)^")
	for i, part := range parts {
		if part == "" || part == "." || part == ".." || (part != "**" && strings.Contains(part, "**")) {
			return "", fmt.Errorf("unsupported managerFilePatterns glob %q", value)
		}
		if part == "**" {
			if i == len(parts)-1 {
				expression.WriteString(".*")
			} else {
				expression.WriteString("(?:[^/]+/)*")
			}
			continue
		}
		for _, c := range part {
			switch c {
			case '*':
				expression.WriteString("[^/]*")
			case '?':
				expression.WriteString("[^/]")
			default:
				expression.WriteString(regexp.QuoteMeta(string(c)))
			}
		}
		if i < len(parts)-1 {
			expression.WriteByte('/')
		}
	}
	expression.WriteByte('$')
	return expression.String(), nil
}

func managerPattern(value string) (pathPattern, error) {
	negative := strings.HasPrefix(value, "!")
	value = strings.TrimPrefix(value, "!")
	var expression string
	var err error
	if strings.HasPrefix(value, "/") {
		end := strings.LastIndex(value, "/")
		if end == 0 || (value[end+1:] != "" && value[end+1:] != "i") {
			return pathPattern{}, fmt.Errorf("unsupported managerFilePatterns regex delimiter or flags %q", value)
		}
		expression = value[1:end]
		if value[end+1:] == "i" {
			expression = "(?i)" + expression
		}
	} else {
		expression, err = globPattern(value)
		if err != nil {
			return pathPattern{}, err
		}
	}
	rx, err := regexp.Compile(expression)
	if err != nil {
		return pathPattern{}, fmt.Errorf("unsupported file selector %q: %w", value, err)
	}
	return pathPattern{negative, rx}, nil
}

func readManagers(file string) ([]pinManager, error) {
	contents, err := os.ReadFile(file)
	if err != nil {
		return nil, err
	}
	var config struct {
		Managers []managerConfig `json:"customManagers"`
	}
	if err := json.Unmarshal(contents, &config); err != nil {
		return nil, err
	}
	var result []pinManager
	for _, declaration := range config.Managers {
		if declaration.Type != "regex" || (declaration.Enabled != nil && !*declaration.Enabled) {
			continue
		}
		if declaration.Strategy != "" && declaration.Strategy != "any" {
			return nil, fmt.Errorf("unsupported matchStringsStrategy %q", declaration.Strategy)
		}
		if len(declaration.Paths) == 0 || len(declaration.MatchStrings) == 0 {
			return nil, fmt.Errorf("regex manager needs managerFilePatterns and matchStrings")
		}
		manager := pinManager{managerConfig: declaration}
		for _, value := range declaration.Paths {
			if value == "*" && len(declaration.Paths) != 1 {
				return nil, fmt.Errorf("wildcard-only managerFilePatterns cannot be combined with other selectors")
			}
			pattern, err := managerPattern(value)
			if err != nil {
				return nil, err
			}
			manager.paths = append(manager.paths, pattern)
		}
		for _, value := range declaration.MatchStrings {
			rx, err := regexp.Compile(value)
			if err != nil || value == "" {
				return nil, fmt.Errorf("unsupported regex manager matchStrings pattern")
			}
			seen := map[string]bool{}
			for _, name := range rx.SubexpNames() {
				if name == "" {
					continue
				}
				if seen[name] {
					return nil, fmt.Errorf("ambiguous repeated matchStrings capture %q", name)
				}
				seen[name] = true
			}
			manager.matches = append(manager.matches, rx)
		}
		result = append(result, manager)
	}
	return result, nil
}

func (m pinManager) selects(file string) bool {
	positive, matched := false, false
	for _, p := range m.paths {
		if p.negative {
			if p.match.MatchString(file) {
				return false
			}
		} else {
			positive = true
			matched = matched || p.match.MatchString(file)
		}
	}
	return !positive || matched
}

func scanFiles(file string, each func([]string) error) error {
	input, err := os.Open(file)
	if err != nil {
		return err
	}
	defer input.Close()
	s := bufio.NewScanner(input)
	for s.Scan() {
		row := strings.Split(s.Text(), "\t")
		if len(row) != 3 {
			return fmt.Errorf("invalid tracked source row")
		}
		if err := each(row); err != nil {
			return err
		}
	}
	return s.Err()
}

func selectFiles(inventory string, managers []pinManager) error {
	return scanFiles(inventory, func(row []string) error {
		encoded, kind, hash := row[0], row[1], row[2]
		file := controls.Replace(encoded)
		for _, m := range managers {
			if !m.selects(file) {
				continue
			}
			if kind != "file" || !digest.MatchString(hash) || !utf8.ValidString(file) || strings.ContainsAny(file, "\x00\r\n\t") ||
				file == "" || file == "." || file == ".." || strings.HasPrefix(file, "/") || strings.HasPrefix(file, "../") || path.Clean(file) != file {
				return fmt.Errorf("managed path %q is outside the regular tracked pin scope", file)
			}
			fmt.Printf("pin\t%s\t%s\n", encoded, hash)
			break
		}
		return nil
	})
}

func capture(rx *regexp.Regexp, value string, match []int, name string) string {
	i := rx.SubexpIndex(name)
	if i <= 0 || match[2*i] < 0 {
		return ""
	}
	return value[match[2*i]:match[2*i+1]]
}

func comparesCounter(versioning, pin string, counterStart, counterEnd int) (bool, error) {
	const prefix = "regex:"
	if !strings.HasPrefix(versioning, prefix) {
		return false, nil
	}
	rx, err := regexp.Compile(strings.TrimPrefix(versioning, prefix))
	if err != nil {
		return false, fmt.Errorf("unsupported regex versioning expression")
	}
	match := rx.FindStringSubmatchIndex(pin)
	if match == nil {
		return false, nil
	}
	hasPrimary, compares := false, false
	build := capture(rx, pin, match, "build")
	seen := map[string]bool{}
	for i, name := range rx.SubexpNames() {
		switch name {
		case "major", "minor", "patch", "build", "revision":
			if seen[name] {
				return false, fmt.Errorf("ambiguous repeated versioning capture %q", name)
			}
			seen[name] = true
			hasPrimary = hasPrimary || name == "major" || name == "minor" || name == "patch"
			start, end := match[2*i], match[2*i+1]
			if start < 0 || (name == "revision" && build == "") {
				continue
			}
			if !decimal.MatchString(pin[start:end]) {
				return false, nil
			}
			compares = compares || (start == counterStart && end == counterEnd)
		}
	}
	return hasPrimary && compares, nil
}

func checkManager(manager pinManager, data, file string) (int, []string, error) {
	measured := 0
	var failures []string
	for _, rx := range manager.matches {
		matches := rx.FindAllStringSubmatchIndex(data, 10000)
		if len(matches) == 10000 {
			return 0, nil, fmt.Errorf("regex manager match limit reached at %q", file)
		}
		for _, match := range matches {
			pin := capture(rx, data, match, "currentValue")
			if manager.CurrentValueTemplate != "" {
				if strings.Contains(manager.CurrentValueTemplate, "{{") {
					return 0, nil, fmt.Errorf("dynamic currentValueTemplate at %q", file)
				}
				pin = manager.CurrentValueTemplate
			}
			pinWithoutTrailingSpace := strings.TrimRight(pin, " \t\r\n")
			count := suffix.FindStringSubmatchIndex(pinWithoutTrailingSpace)
			if count == nil {
				continue
			}
			measured++
			versioning := manager.VersioningTemplate
			if versioning == "" {
				versioning = capture(rx, data, match, "versioning")
			}
			if strings.Contains(versioning, "{{") {
				return 0, nil, fmt.Errorf("dynamic versioningTemplate at %q for pin %q", file, pin)
			}
			compares, err := comparesCounter(versioning, pin, count[2], count[3])
			if err != nil {
				return 0, nil, fmt.Errorf("%q at %q: %w", pin, file, err)
			}
			if compares {
				continue
			}
			dep := manager.DepNameTemplate
			if dep == "" {
				dep = capture(rx, data, match, "depName")
			}
			failures = append(failures, fmt.Sprintf("Renovate manager %q at %q has no numeric comparison capture for the suffix in %q", dep, file, pin))
		}
	}
	return measured, failures, nil
}

func inspectFiles(root, selected string, managers []pinManager) (int, error) {
	measured := 0
	var failures []string
	err := scanFiles(selected, func(row []string) error {
		file := controls.Replace(row[1])
		data, err := os.ReadFile(filepath.Join(root, filepath.FromSlash(file)))
		if err != nil || !utf8.Valid(data) {
			return fmt.Errorf("managed pin %q is unavailable or not UTF-8", file)
		}
		for _, manager := range managers {
			if !manager.selects(file) {
				continue
			}
			count, bad, err := checkManager(manager, string(data), file)
			if err != nil {
				return err
			}
			measured += count
			failures = append(failures, bad...)
		}
		return nil
	})
	if err != nil {
		return 2, err
	}
	if len(failures) > 0 {
		fmt.Println(strings.Join(failures, "\n"))
		return 1, nil
	}
	if measured == 0 {
		fmt.Println("no captured Mavericks release counters")
	} else {
		fmt.Printf("Renovate versioning compares the captured suffix for %d managed pin(s)\n", measured)
	}
	return 0, nil
}

func run(args []string) (int, error) {
	if len(args) < 3 {
		return 2, fmt.Errorf("missing native counter inspection arguments")
	}
	managers, err := readManagers(args[1])
	if err != nil {
		return 2, err
	}
	switch {
	case args[0] == "select" && len(args) == 3:
		err := selectFiles(args[2], managers)
		if err != nil {
			return 2, err
		}
		return 0, nil
	case args[0] == "inspect" && len(args) == 4:
		return inspectFiles(args[2], args[3], managers)
	default:
		return 2, fmt.Errorf("invalid native counter inspection arguments")
	}
}

func main() {
	code, err := run(os.Args[1:])
	if err != nil {
		fmt.Fprintln(os.Stderr, "renovate-counter:", err)
	}
	os.Exit(code)
}
