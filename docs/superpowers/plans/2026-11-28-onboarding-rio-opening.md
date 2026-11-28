# Onboarding Rio Opening Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace onboarding screen 1 (India hospital story) with the one-screen Rio story David approved in Figma.

**Architecture:** Only the `night` screen's HTML in `web/live/js/onboard.js` and one header on `nosignal` change. The map is a static picture exported from Figma at 3x. Step names and order (`web/js/onboarding.js`) stay the same.

**Tech Stack:** Plain JS modules, service worker cache, Figma export.

**Spec:** `docs/superpowers/specs/2026-11-28-onboarding-rio-opening-design.md`

## Global Constraints

- Copy, exactly: top "Lapa, Rio de Janeiro · 1:40 a.m."; story "An American tourist was walking back from a bar in Rio at night. His map took the quickest way, into a dangerous area, and never warned him. Beacon shows you the areas to avoid and walks you around them."; button "Next"; source "Areas from official travel advice (New Zealand's SafeTravel)."
- No all-caps chips, glows or gradients. Blue #2F6BFF is the main color; red only for the danger area.
- Bump `CACHE` in `web/live/sw.js` (v14 → v15) and list the new image.

## Review Focus

- Small phones (375 wide): the story and button fit without the button falling below the fold.
- Desktop width (the `@media` rule at `live.css:120` makes `.onb-story` 26px): text still fits.
- Skip on screen 1 still goes to the next ask (unchanged `skipTo`).
- Offline: the new image is in the service-worker list.
- The source line is readable (not white on cream).

---

### Task 1: Rio opening screen

**Files:**
- Create: `web/live/img/onb-rio.png` (Figma node 76:2164's "Map" frame, temporary copy rescaled 3x, screenshot, copy deleted)
- Modify: `web/live/js/onboard.js` (`night` screen, `nosignal` header)
- Modify: `web/live/sw.js` (cache v15, `img/onb-rio.png` in place of `img/onb-night.png`)

- [ ] Step 1: Export the map picture to `web/live/img/onb-rio.png`.
- [ ] Step 2: `night` renders `top("Lapa, Rio de Janeiro · 1:40 a.m.")`, the picture (alt: "Map: his map's route goes through a dangerous area; Beacon's route goes around it"), the story as `h2.onb-story`, `button#go` "Next", and the source as `p.small.center-text`.
- [ ] Step 3: `nosignal` header becomes "In a small town in India, no signal".
- [ ] Step 4: Update `web/live/sw.js`.
- [ ] Step 5: Run `cd web && npx vitest run` (183 pass) and the e2e suite (5 pass).
- [ ] Step 6: Look at http://localhost:4173/live/?reset at 393x852 and 375x667; compare with the Figma frame.
- [ ] Step 7: Commit, push `beacon/researched-areas`, deploy hosting.
