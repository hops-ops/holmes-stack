import models.ai.com.ops.hops.v1alpha1 as stacksv1alpha1
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1

# ==============================================================================
# Unit tests for HolmesStack XRD
#
# Philosophy: test YOUR API, not the provider's.
# ==============================================================================

_items = [
    # ==========================================================================
    # Test 1: default recommend-and-PR mode wires observe-stack and gitops-stack
    #         and leaves the Remediation MCP disabled.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "default-recommend-and-pr"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec.clusterName = "my-cluster"
            }
            assertResources = [
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "holmes-namespace"
                    spec.forProvider.manifest.metadata.name = "holmes"
                }
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.forProvider = {
                        chart = {
                            name = "holmes"
                            repository = "https://robusta-charts.storage.googleapis.com"
                            # renovate: datasource=helm depName=holmes registryUrl=https://robusta-charts.storage.googleapis.com
                            version = "0.50.0"
                        }
                        namespace = "holmes"
                        values = {
                            customServiceAccountName = "holmes"
                            operator.enabled = True
                            mcpAddons.kubernetesRemediation.enabled = False
                            mcpAddons.github.enabled = False
                            toolsets = {
                                "kubernetes/core" = {enabled = True}
                                "kubernetes/logs" = {enabled = True}
                                "prometheus/metrics" = {
                                    enabled = True
                                    config.prometheus_url = "http://kube-prometheus-stack-prometheus.monitoring.svc:9090"
                                }
                                "kubernetes/kube-prometheus-stack" = {enabled = True}
                                "grafana/loki" = {
                                    enabled = True
                                    config.api_url = "http://loki-gateway.monitoring.svc:80"
                                }
                                "grafana/tempo" = {
                                    enabled = True
                                    config.api_url = "http://tempo.monitoring.svc:3200"
                                }
                                "argocd/core" = {enabled = True}
                            }
                        }
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 2: opt-in Remediation MCP is gated and scoped; Holmes SA stays named.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "opt-in-remediation-mcp"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec = {
                    clusterName = "my-cluster"
                    remediation.mcp.enabled = True
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.forProvider.values.mcpAddons.kubernetesRemediation = {
                        enabled = True
                        config = {
                            allowedCommands = "delete,scale,rollout,drain,cordon,uncordon"
                            allowArbitraryKubectlCommands = False
                        }
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 3: custom observe-stack and Argo CD endpoints override defaults.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "custom-endpoints"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec = {
                    clusterName = "my-cluster"
                    observe = {
                        namespace = "observability"
                        prometheus.url = "http://prometheus.observability.svc:9090"
                        alertmanager.url = "http://alertmanager.observability.svc:9093"
                        loki.url = "http://loki.observability.svc:3100"
                        tempo.url = "http://tempo.observability.svc:3200"
                    }
                    gitops = {
                        namespace = "argo"
                        server = "argocd-server.argo.svc.cluster.local"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.forProvider.values.toolsets = {
                        "prometheus/metrics" = {config.prometheus_url = "http://prometheus.observability.svc:9090"}
                        "grafana/loki" = {config.api_url = "http://loki.observability.svc:3100"}
                        "grafana/tempo" = {config.api_url = "http://tempo.observability.svc:3200"}
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 4: Pod Identity uses the configured ServiceAccount name and namespace.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "pod-identity-service-account"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec = {
                    clusterName = "prod-cluster"
                    namespace = "holmes"
                    serviceAccount.name = "holmes-bedrock"
                    llm.provider = "bedrock"
                    llm.region = "us-west-2"
                    podIdentity = {
                        enabled = True
                        region = "us-west-2"
                    }
                }
            }
            assertResources = [
                {
                    apiVersion = "aws.hops.ops.com.ai/v1alpha1"
                    kind = "PodIdentity"
                    metadata.name = "holmes-holmes"
                    spec = {
                        clusterName = "prod-cluster"
                        region = "us-west-2"
                        serviceAccount = {
                            name = "holmes-bedrock"
                            namespace = "holmes"
                        }
                    }
                }
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.forProvider.values = {
                        customServiceAccountName = "holmes-bedrock"
                        modelList.bedrock.aws_region_name = "us-west-2"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 5: GitHub and Slack secret refs enable recommend-and-PR integrations.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "github-and-slack-secret-refs"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec = {
                    clusterName = "my-cluster"
                    github.secretRef.name = "holmes-github"
                    slack.secretRef.name = "holmes-slack"
                    slack.channel = "#platform-alerts"
                }
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.forProvider.values.mcpAddons.github = {
                        enabled = True
                        auth.secretName = "holmes-github"
                    }
                }
            ]
        }
    }

    # ==========================================================================
    # Test 6: provider config refs default to clusterName.
    # ==========================================================================
    metav1alpha1.CompositionTest {
        metadata.name = "provider-config-refs-default-to-cluster-name"
        spec = {
            compositionPath = "apis/holmesstacks/composition.yaml"
            xrdPath = "apis/holmesstacks/definition.yaml"
            timeoutSeconds = 60
            validate = False
            xr = stacksv1alpha1.HolmesStack {
                metadata.name = "holmes"
                spec.clusterName = "prod-cluster"
            }
            assertResources = [
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "Release"
                    metadata.name = "holmes-holmes"
                    spec.providerConfigRef = {
                        name = "prod-cluster"
                        kind = "ProviderConfig"
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "Object"
                    metadata.name = "holmes-namespace"
                    spec.providerConfigRef = {
                        name = "prod-cluster"
                        kind = "ProviderConfig"
                    }
                }
            ]
        }
    }
]

items = _items
