# Contributing to PaceBar

Thanks for your interest in contributing to **PaceBar**!

## Core Principles
1. **Stay ultra-lightweight**: keep zero external dependencies, avoid background polling tighter than 60s, and keep the Menu Bar rendered in pure CoreGraphics (`NSImage`) rather than persistent SwiftUI views.
2. **Keep the UI minimal**: match native macOS proportions, monochrome-first styling, and clear 1:1 meter readings.

## Adding a New Provider
1. Add a lightweight `URLSession` service in `Sources/PaceBar/` (see `DeepSeekService.swift` as a reference).
2. Register the provider in `QuotaStore.defaultProviders()` and hook its refresh call into `QuotaStore.refreshAll()`.
3. Test with `./build_and_run.sh` and verify idle CPU (`0.0%`) and memory footprint with `ps`.

## Pull Requests
- Keep PRs focused and small.
- Describe the change and include a screenshot if modifying the Menu Bar icon or popover UI.
