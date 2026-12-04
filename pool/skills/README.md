# Skills

Fem domenenøytrale skills i [agentskills.io](https://agentskills.io/specification)-format (`<navn>/SKILL.md` med `name` og `description` i frontmatter). Hver skill hører til ett kontroll-lag, og det står i `metadata.control-layer`.

| Skill | Kontroll-lag | Startes av |
| :--- | :--- | :--- |
| [`clarify-intent`](./clarify-intent/SKILL.md) | L1: intensjon og invarianter | modell eller menneske |
| [`plan-node`](./plan-node/SKILL.md) | L3: noder og avhengigheter | modell eller menneske |
| [`execute-node`](./execute-node/SKILL.md) | L2: fase- og godkjenningsport | **bare menneske** |
| [`install-guards`](./install-guards/SKILL.md) | L4: runtime-port | **bare menneske** |
| [`verify-node`](./verify-node/SKILL.md) | L5: uavhengig verifikasjon | modell eller menneske |

## `disable-model-invocation`: hard port eller myk regel?
`execute-node` og `install-guards` har `disable-model-invocation: true` øverst i frontmatter.
- **Claude Code** leser feltet der og lar bare mennesket starte skillen. Der er det en **hard port**.
- **agentskills.io-spesifikasjonen** kjenner ikke feltet. Den anbefaler `metadata` for egne egenskaper, men forbyr ikke ekstra felt. Andre harnesser ignorerer feltet, og der er grensen bare en **myk regel** (teksten i skillen).

Skillene viser til stier i målrepoet (`AGENTS.md`, `docs/begreper.md`, `plan/`) som tekst, ikke som lenker, fordi de kopieres til en annen katalog (`.claude/skills/`).
