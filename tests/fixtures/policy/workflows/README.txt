Immutable public workflow corpus, frozen 2026-12-01 from committed local Git objects.
index.tsv records repository under Mavergreen, source revision, original path, input SHA256,
fixture filename and SHA256 of the source-located typed node stream. No network during tests.
All 177 public copies were checked against public API repository enumeration before promotion.
Seven historical alacritty workflows were also frozen/tested locally but are not distributed:
that repository no longer resolves through the API. Their absence is not a claim of support
for unknown workflows. The local full prototype covered 184 inputs with zero differences in
structure/scalar values versus the existing development-only PyYAML reference parser.
The YAML reader is intentionally a workflow subset, not a general YAML implementation.
Unsupported forms fail with source location and no published model. Anchors, aliases, merges,
tags, directives, complex keys and multi-document streams are currently unsupported; none
occurs in this corpus. Supporting new caller syntax requires a regression and an adapter.

The .workflow extension marks frozen source as test data, keeping historical upstream
comments out of gates for authored runnable .yml files. Source bytes remain exact.
The corpus test checks the entire directory inventory as well as every digest.
