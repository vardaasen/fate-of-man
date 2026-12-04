---
id: FOM-03
title: "Kuratert verktøy-pool (pool/)"
level: strategic
status: done
approved: true
depends_on: ["FOM-01", "FOM-02"]
tools: ["read", "edit", "bash"]
---

# FOM-03 · Verktøy-pool (`pool/`)

## Mål
Samle dine beste portable skills, maler og fail-closed hooks i `pool/` som ren, kode-fri kilde til sannhet. Poolen skal kunne brukes manuelt før `fate init` finnes (FOM-07).
1. **`pool/skills/`:** Skills i `agentskills.io`-format (`SKILL.md`).
2. **`pool/profiles/{lett,solo-ux,fler-agent}/PROFILE.md`:** Kopieringstabeller over felles maler i `pool/templates/` (`AGENTS.md.tmpl` med profilblokker, pekerfiler, `begreper.md`). Lenkene peker bare til stier i målrepoet.
3. **`pool/hooks/`:** Fail-closed hooks som aldri slipper gjennom stille.
4. **`pool/templates/plan-node.md`:** Nodemal som følger skjemaet fra FOM-02.

## Definition of Done
- [x] `pool/` inneholder kuraterte, domenenøytrale maler og skills uten maskinstier (verifisert med grep).
- [x] Profiler og maler lenker bare til filer som finnes i målrepoet etter kopiering (verifisert ved simulert kopiering).
- [x] Teorien fra FOM-01 dupliseres ikke, bare navngis.
- [x] Hookene feiler lukket (exit 2) i alle testede feiltilfeller, og `require-executable-node.sh` og `protect-approved.sh` gir ingen deadlock.
- [x] `pool/templates/plan-node.md` validerer mot `docs/schema/`.
