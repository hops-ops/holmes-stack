# holmes-stack

A single Crossplane resource that installs [HolmesGPT](https://holmesgpt.dev) on a hops-ops EKS cluster and wires it to the platform observability and GitOps stacks.

## Why HolmesStack?

HolmesGPT can investigate Kubernetes incidents from metrics, logs, traces, and Argo CD state. A raw Helm install leaves that wiring, RBAC, and remediation policy to each cluster.

HolmesStack installs the official `robusta/holmes` chart and applies hops-ops defaults:

- Prometheus, Alertmanager, Loki, and Tempo URLs from `observe-stack`
- Argo CD `argocd/core` tools from `gitops-stack`
- Recommend-and-PR remediation through GitHub, with Slack notifications
- Read-only Holmes ServiceAccount RBAC, including Crossplane status
- Optional EKS Pod Identity for Amazon Bedrock
- Kubernetes Remediation MCP disabled unless explicitly enabled

## What Gets Deployed

| Resource | Purpose |
|----------|---------|
| Namespace | Holmes install namespace, default `holmes` |
| Helm Release | `robusta/holmes` chart `0.50.0` |
| PodIdentity | Optional `aws.hops.ops.com.ai/PodIdentity` for the Holmes ServiceAccount |
| Usage | Deletes the Helm release before the namespace |

Default observe-stack endpoints, all overridable in `spec.observe`:

| Signal | Default URL |
|--------|-------------|
| Prometheus | `http://kube-prometheus-stack-prometheus.monitoring.svc:9090` |
| Alertmanager | `http://kube-prometheus-stack-alertmanager.monitoring.svc:9093` |
| Loki | `http://loki-gateway.monitoring.svc:80` |
| Tempo | `http://tempo.monitoring.svc:3200` |

Default Argo CD server: `argocd-server.argocd.svc.cluster.local`.

## Getting Started

Create the LLM Secret in the Holmes namespace, then apply a minimal claim. The default provider is Anthropic and the default Secret is `holmes-llm` / `api-key`.

```yaml
apiVersion: hops.ops.com.ai/v1alpha1
kind: HolmesStack
metadata:
  name: holmes
  namespace: default
spec:
  clusterName: my-cluster
```

This deploys HolmesGPT in recommend-and-PR mode:

- `kubernetes/core` and `kubernetes/logs` query the API on demand
- `prometheus/metrics`, `kubernetes/kube-prometheus-stack`, `grafana/loki`, and `grafana/tempo` point at observe-stack
- `argocd/core` reads Argo CD with a token from Secret `holmes-argocd`
- Kubernetes Remediation MCP stays off, so Holmes does not patch live objects that Argo CD owns

## Recommend-and-PR

Live writes are opt-in. The default path is diagnosis plus a GitHub pull request against the GitOps repository.

```yaml
apiVersion: hops.ops.com.ai/v1alpha1
kind: HolmesStack
metadata:
  name: holmes
  namespace: default
spec:
  clusterName: production-cluster
  github:
    secretRef:
      name: holmes-github
      key: token
    repository: hops-ops/hops-gitops
  slack:
    secretRef:
      name: holmes-slack
      key: token
    channel: "#platform-alerts"
  remediation:
    mode: recommend-and-pr
    mcp:
      enabled: false
```

The GitHub Secret must contain the chart key `token`. Slack uses `SLACK_TOKEN` from the referenced Secret.

## LLM providers

`spec.llm` selects Anthropic, OpenAI, Amazon Bedrock, or an OpenAI-compatible endpoint. API keys come from Kubernetes Secrets. Bedrock uses the default AWS credential chain, which EKS Pod Identity can supply.

```yaml
spec:
  llm:
    provider: openai-compatible
    model: openai/llama-3.1
    baseUrl: https://llm.internal.example/v1
    secretRef:
      name: holmes-llm
      key: api-key
```

## EKS Pod Identity

Enable Pod Identity when Holmes should call Bedrock or inspect AWS without static keys. The stack composes `aws.hops.ops.com.ai/v1alpha1` `PodIdentity` for the Holmes ServiceAccount.

```yaml
spec:
  clusterName: production-cluster
  serviceAccount:
    name: holmes
  llm:
    provider: bedrock
    region: us-east-1
  podIdentity:
    enabled: true
    region: us-east-1
```

## Optional live remediation

Set `spec.remediation.mcp.enabled: true` only when approval-gated live actions are required. The MCP allowlist defaults to pod deletes, scaling, rollouts, and node drain/cordon. Holmes ServiceAccount permissions stay read-only; write RBAC belongs to the Remediation MCP ServiceAccount.

## Overrides

`spec.values` merges on top of stack defaults. `spec.overrideAllValues` replaces them.

## Development

```bash
make render
make test
make e2e
```
