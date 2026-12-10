# Lokal isolasjon med Tart (T2-flyt)

`fate-vm.sh` kjører en macOS-VM med Tart slik at agentprosessen fysisk ikke kan skrive til hovedrepoet eller `.git/` på verten (ADR-005). Hovedrepoet deles skrivebeskyttet (`:ro`) inn i gjesten for `git fetch` og `git rebase`. Agenten arbeider i en egen klone på VM-ens disk (`~/work/<reponavn>`), og bare commits kommer ut når mennesket henter og kontrollerer dem på verten med `fate merge --from`.

## Krav

- **Tart** installert på Apple Silicon-vert (`brew install openai/tools/tart`).
- **Base-image** lastet ned på forhånd (`tart pull ghcr.io/cirruslabs/macos-golden-gate-xcode:27.2`). Image-et er **77 GB** å laste ned og tar **83 GB** på disk i `~/.tart/cache/OCIs/`. `fate-vm.sh up` laster ikke ned image-et automatisk.
- **Maks to macOS-VM-er samtidig:** Apples `Virtualization.framework` og macOS-lisensen tillater maksimalt to aktive macOS-gjester på én vert.
- **Apple `container` må være stoppet:** Kjører `container system`, opptar den `192.168.64.0/24` og hindrer kontakt med Tart-VM-en. `fate-vm.sh up` stopper hvis `container system` kjører.

## Daglig flyt

1. **Start VM og lag klone i gjesten:**
   ```bash
   ./pool/isolation/tart/fate-vm.sh up agent-1 .
   ```
   Tilstand (engangsnøkkel, IP og logger) lagres i `${XDG_STATE_HOME:-~/.local/state}/fate-vm/agent-1/`, aldri i repoet. Merk at `:ro`-delingen viser hele arbeidstreet på verten, også usporede og ignorerte filer (for eksempel `.env`), slik at agenten kan lese dem.

2. **Logg inn i VM-en og la agenten arbeide:**
   ```bash
   ./pool/isolation/tart/fate-vm.sh ssh agent-1
   ```
   Inne i VM-en ligger klonen i `~/work/<reponavn>` med `origin` mot det skrivebeskyttede hovedrepoet. Agenten oppretter en agent-gren, bygger, tester, rebaser og committer der.

3. **Hent merge-kommandoen på verten og slå sammen:**
   ```bash
   ./pool/isolation/tart/fate-vm.sh fetch-cmd agent-1 feat/min-gren
   ```
   `fetch-cmd` skriver ut hele `GIT_SSH_COMMAND='...' fate merge <gren> --from ssh://...`-kommandoen uten å kjøre den. Mennesket kontrollerer og kjører selv `fate merge` i hovedrepoet på verten.

4. **Stopp og slett VM-en og nøkkelen:**
   ```bash
   ./pool/isolation/tart/fate-vm.sh down agent-1
   ```

## Innlogging for Claude Code i VM-en

`fate-vm.sh` håndterer ikke tokens. For å kjøre Claude Code med abonnement inne i VM-en uten å skrive tokenet til disk eller kommandolinjehistorikk:

1. Opprett et OAuth-token på verten ved å kjøre `claude setup-token` **alene** i terminalen (ikke i en limt blokk), og lagre det i 1Password.
2. Legg bare `op://`-referansen i en miljøfil utenfor repoet, for eksempel `~/.config/fate-vm/claude.env.op` (`CLAUDE_CODE_OAUTH_TOKEN=op://...`).
3. Send tokenet fra verten via `op run` over `stdin` til `bash` i VM-en, slik at det bare leses inn i miljøet til prosessen:
   ```bash
   op run --env-file="$HOME/.config/fate-vm/claude.env.op" -- bash -c '
     printf "%s\n" "$CLAUDE_CODE_OAUTH_TOKEN" | \
     ./pool/isolation/tart/fate-vm.sh ssh agent-1 "bash -c '\''
       IFS= read -r CLAUDE_CODE_OAUTH_TOKEN
       export CLAUDE_CODE_OAUTH_TOKEN
       unset ANTHROPIC_API_KEY
       cd ~/work/<reponavn>
       claude -p \"Din instruks\" </dev/null
     '\''"
   '
   ```

## Hvorfor klonen må ligge på VM-ens disk

I prøve T1 (delt klone via virtiofs) feilet `swift build --product FateMonitor` fordi indeks-lageret i Xcode gjør atomiske `rename`-operasjoner som virtiofs-delingen ikke tåler. I T2 ligger klonen på VM-ens egen APFS-disk (`~/work/<reponavn>`), der både `swift build --product FateMonitor` og `swift test` passerer. Se funnene i [issue #10](https://github.com/vardaasen/fate-of-man/issues/10#issuecomment-7588129277).

## Rester og opprydding

`fate-vm.sh down <navn>` sletter selve VM-en og tilstandskatalogen under `~/.local/state/fate-vm/<navn>/`. Følgende blir likevel liggende etter bruk og må ryddes ved behov:

- **Base-image i `~/.tart/cache/OCIs/`** (83 GB): fjernes med `tart delete <image>` eller `rm -rf ~/.tart/cache`.
- **OAuth-token fra `claude setup-token`** (gyldig i ett år): må trekkes tilbake manuelt når det ikke lenger skal brukes.
- **Utdaterte DHCP-leieavtaler** i `/var/db/dhcpd_leases` over tid ved hyppige VM-starter.

Sporing og oversikt over slike rester følges opp i [issue #14](https://github.com/vardaasen/fate-of-man/issues/14).

## Forbehold

Valget av T2 med Tart er foreløpig. Forbeholdene om nedlastingsterskel, utestet mindre image, utgående NAT-nettverk mot verten, grensen på to samtidige macOS-VM-er og senere revurdering av Claude Code `/sandbox` står i [beslutningskommentaren i issue #10](https://github.com/vardaasen/fate-of-man/issues/10#issuecomment-7588383936).
