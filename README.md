# PEFY-TECH DevTech

## PEFY Agent Collaboration Fabric

This repository contains the governed integration layer used to make PEFY agent frameworks cooperate without turning every framework into an always-on process.

### Design rule

**Install broadly. Execute selectively.**

MƐTAPEFYON Ω / MƐTAFLOW Ω remains the control plane. CrewAI, DeerFlow, Agency Agents, n8n and the extended runtimes are adapters selected by capability. Shared state, events and ingress are standardized through PostgreSQL, NATS, Redis and Nginx. Runtime-to-runtime work uses MCP, HTTP/JSON or the versioned event envelope.

### Core roles

| Capability | Primary | Collaborators |
| --- | --- | --- |
| Team / crew collaboration | CrewAI | Agency Agents |
| Deep research / sandbox exploration | DeerFlow | CrewAI |
| Deterministic business automation | n8n | CrewAI |
| Specialist persona selection | Agency Agents | Control plane |
| Scoped memory | Claude-Mem adapter | Control plane |
| Experimental autonomous execution | Selected extended runtime | Control plane + approval gates |

The full registry is `agent-fabric/registry.json`.

### Bootstrap

Clone/update core components only:

```bash
PEFY_FABRIC_INSTALL_DEPS=1 bash agent-fabric/bootstrap.sh
```

Clone/update **all registered components** and install detected dependencies:

```bash
PEFY_FABRIC_SCOPE=all PEFY_FABRIC_INSTALL_DEPS=1 bash agent-fabric/bootstrap.sh
```

The bootstrap is idempotent. Existing repositories are fetched and fast-forwarded when safe. Divergent local work is preserved instead of force-reset.

### Start shared infrastructure

```bash
export PEFY_POSTGRES_PASSWORD='replace-with-secret-manager-value'
docker compose -f agent-fabric/compose.yaml up -d
```

The gateway binds to `127.0.0.1:8080` by default. Set `PEFY_GATEWAY_BIND=0.0.0.0` only behind the required external TLS/WAF/Zero-Trust boundary.

### Verify before claiming readiness

```bash
bash agent-fabric/verify.sh
```

Optional live probes can be added without changing the verifier:

```bash
export PEFY_GATEWAY_HEALTH_URL=http://127.0.0.1:8080/healthz
export PEFY_DEERFLOW_HEALTH_URL=http://127.0.0.1:8080/deer/healthz
export PEFY_CREWAI_HEALTH_URL=http://127.0.0.1:8080/crew/healthz
export PEFY_N8N_HEALTH_URL=http://127.0.0.1:8080/n8n/healthz
bash agent-fabric/verify.sh
```

A repository being present is **not** proof that a service is installed, configured or production-ready. Production status requires the verifier plus live target evidence, authenticated integration checks, security review, backup/restore, rollback and workload tests.

### Routing smoke tests

```bash
cd agent-fabric
python -m unittest -v test_router.py
python router.py team_collaboration
python router.py deep_research
python router.py deterministic_automation --privileged
```

Privileged actions are fail-closed and receive a human-approval requirement in the dispatch plan.

### Collaboration contract

Every cross-runtime message should conform to `agent-fabric/event-envelope.schema.json` and carry at minimum:

- tenant and project isolation identifiers
- trace and run identifiers
- idempotency key
- source runtime and target capability
- security classification
- evidence references
- explicit approval state when required

### Resource policy

Heavy agent runtimes remain cold unless selected for a task. This reduces memory consumption, avoids duplicated schedulers and prevents multiple autonomous frameworks from competing for the same tools or authority. NATS handles collaboration events, PostgreSQL owns durable control-plane state, Redis provides cache/locking semantics, and Nginx provides the controlled ingress surface.

### Upgrade policy

Upstream framework updates are not force-merged into PEFY forks. Each upgrade must pass the Agent Fabric CI gates and compatibility tests before adoption. This is especially important for agent runtimes with changing project definitions, state models, tool contracts or memory behavior.
