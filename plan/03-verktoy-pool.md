---
id: FOM-03
title: "Kuratert verktøy-pool (pool/)"
layer: strategic
status: backlog
approved: false
depends_on: ["FOM-01", "FOM-02"]
tools: ["read", "edit"]
---

# FOM-03 · Verktøy-pool (`pool/`)

## Mål
Samle dine beste portable skills, maler og fail-closed hooks i `pool/` som ren, kode-fri kilde til sannhet. Poolen skal kunne brukes manuelt før `fate init` finnes (FOM-07).
1. **`pool/skills/`:** Skills i `agentskills.io`-format (`SKILL.md`).
2. **`pool/profiles/{lett,solo-ux,fler-agent}/AGENTS.md`:** Profiler som lenker til dokumentasjonen fra FOM-01 i stedet for å duplisere den.
3. **`pool/hooks/`:** Fail-closed hooks som aldri slipper gjennom stille.
4. **`pool/templates/plan-node.md`:** Nodemal som følger skjemaet fra FOM-02.

## Definition of Done
- [ ] `pool/` inneholder kuraterte, domenenøytrale maler og skills uten maskinstier (verifisert med grep).
- [ ] Hver profil lenker til FOM-01-dokumentasjonen og dupliserer den ikke.
- [ ] `pool/templates/plan-node.md` validerer mot `docs/schema/`.
