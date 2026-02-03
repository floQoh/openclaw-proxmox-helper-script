# OpenClaw auf Proxmox – LXC + Docker Sandbox (mit ChatGPT / OpenAI)

## Ziel
Dieses Repository beschreibt einen **sauberen, reproduzierbaren und sicheren Betrieb von OpenClaw** in einer **Proxmox-Sandbox**.

Der Fokus liegt auf:
- maximaler **Isolation** (unprivilegierter LXC + Docker)
- kontrollierten **Ressourcen** (RAM / Heap / Limits)
- sauberer **Anbindung von ChatGPT (OpenAI API)**
- klarer Trennung zwischen **Host**, **Sandbox** und **Agent**

Ideal für:
- Research & Experimente
- sichere Agent-Tests
- kontrollierte Chat/API-Gateways

---

## Architektur

| Ebene | Zweck |
|------|------|
| **Proxmox Host** | Orchestrierung, Snapshots, Isolation |
| **Unprivilegierter LXC** | UID/GID-Mapping, Kernel-Sharing |
| **Docker im LXC** | Kurzlebige, begrenzte Laufzeit |
| **OpenClaw** | Chat-/Agent-Gateway |

```
Proxmox
 └─ LXC (unprivileged)
     └─ Docker
         └─ OpenClaw
```

---

## Voraussetzungen

| Komponente | Empfehlung |
|-----------|------------|
| Proxmox VE | ≥ 8.x |
| CT RAM | ≥ 6 GB |
| Docker Memory | ≥ 4 GB |
| Node Heap | ≥ 3 GB |
| Internet | outbound only |

---

## Installation Proxmox

Die Installation erfolgt **innerhalb eines Docker-Containers im LXC**:

Start Skript in Proxmox Shell

If you are happy with that helper skrikt: byemeacoffe: https://www.buymeacoffee.com/flo0oh

---

## OpenClaw Onboarding

Beim ersten Start erscheint ein **Security-Onboarding**.

Empfehlung:
- **Yes** bestätigen (lokale Sandbox, keine Tools aktiv)
- keine Ports freigeben
- keine Secrets hinterlegen

---

## Betrieb – Wichtige Befehle

| Aktion | Befehl |
|------|-------|
| Status | `openclaw status` |
| Version | `openclaw version` |
| Logs | `openclaw logs` |
| Start | `openclaw start` |
| Stop | `openclaw stop` |
| Neustart | `openclaw restart` |

---

## Security Audits (empfohlen)

```bash
openclaw security audit
openclaw security audit --deep
openclaw security audit --fix
```

---

## Proxmox Snapshot (Rollback-Sicherheit)

```bash
pct snapshot 2210 openclaw-clean
```

Rollback jederzeit möglich.

---

## ChatGPT / OpenAI API anbinden

### 1. OpenAI API-Key setzen

**Nicht ins Repo schreiben!**

```bash
export OPENAI_API_KEY="sk-xxxxxxxxxxxxxxxx"
```

Optional persistent:

```bash
nano ~/.profile
# export OPENAI_API_KEY=...
```

---

### 2. OpenAI Provider in OpenClaw hinzufügen

```bash
openclaw providers add openai \
  --model gpt-4.1 \
  --env OPENAI_API_KEY
```

Prüfen:

```bash
openclaw providers list
```

---

### 3. OpenAI als Default setzen

```bash
openclaw config set default.provider openai
```

---

### 4. ChatGPT über OpenClaw nutzen

Interaktiv:

```bash
openclaw chat
```

Direkt:

```bash
openclaw ask "Erkläre Kubernetes NetworkPolicies einfach."
```

---

### 5. Modell wechseln

| Modell | Befehl |
|------|-------|
| GPT-4.1 | `--model gpt-4.1` |
| GPT-4.1-mini | `--model gpt-4.1-mini` |
| GPT-4o | `--model gpt-4o` |

```bash
openclaw providers update openai --model gpt-4.1-mini
```

---

## Sicherheit – Baseline-Regeln

**Empfohlen:**
- keine Tools aktivieren ohne Need
- keine Host-Mounts
- keine Secrets im Filesystem
- kein öffentliches Exposure

OpenClaw ist mächtig – **Least Privilege** ist Pflicht.

---

## Fazit

Dieses Setup bietet:
- starke Isolation
- reproduzierbare Installation
- saubere ChatGPT-Integration
- volle Kontrolle über Risiken

Perfekt für kontrollierte Agent-Experimente.

---
