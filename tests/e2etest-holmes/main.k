import datetime
import math
import models.ai.com.ops.hops.v1alpha1 as stacksv1alpha1
import models.io.upbound.dev.meta.v1alpha1 as metav1alpha1

# ==============================================================================
# E2E Test for HolmesStack (Kubernetes-only)
#
# Installs the HolmesGPT Helm chart with a dummy LLM secret. Observe-stack and
# Argo CD are not required for the Helm release to become Ready. Remediation
# MCP stays disabled. No cloud credentials needed.
#
# Run: make e2e
# Run without cleanup: up test run tests/e2etest-holmes --e2e --skip-control-plane-cleanup
# ==============================================================================

_now = str(int(math.floor(datetime.ticks())))
_test_name = "e2e-holmes-" + _now

_items = [
    metav1alpha1.E2ETest {
        metadata.name = "holmes-e2e"
        spec = {
            crossplane = {
                autoUpgrade.channel = "Rapid"
            }
            defaultConditions = ["Ready"]
            timeoutSeconds = 1800
            cleanupTimeoutSeconds = 900
            skipDelete = False

            extraResources = [
                {
                    apiVersion = "rbac.authorization.k8s.io/v1"
                    kind = "ClusterRoleBinding"
                    metadata.name = "crossplane-system-cluster-admin"
                    roleRef = {
                        apiGroup = "rbac.authorization.k8s.io"
                        kind = "ClusterRole"
                        name = "cluster-admin"
                    }
                    subjects = [
                        {
                            kind = "Group"
                            name = "system:serviceaccounts:crossplane-system"
                            apiGroup = "rbac.authorization.k8s.io"
                        }
                    ]
                }
                {
                    apiVersion = "helm.m.crossplane.io/v1beta1"
                    kind = "ProviderConfig"
                    metadata = {
                        name = "default"
                        namespace = "default"
                    }
                    spec = {
                        credentials = {
                            source = "InjectedIdentity"
                        }
                    }
                }
                {
                    apiVersion = "kubernetes.m.crossplane.io/v1alpha1"
                    kind = "ProviderConfig"
                    metadata = {
                        name = "default"
                        namespace = "default"
                    }
                    spec = {
                        credentials = {
                            source = "InjectedIdentity"
                        }
                    }
                }
                {
                    apiVersion = "v1"
                    kind = "Namespace"
                    metadata.name = "holmes"
                }
                {
                    apiVersion = "v1"
                    kind = "Secret"
                    metadata = {
                        name = "holmes-llm"
                        namespace = "holmes"
                    }
                    stringData = {
                        "api-key" = "e2e-placeholder"
                    }
                }
            ]

            manifests = [
                stacksv1alpha1.HolmesStack {
                    metadata = {
                        name = _test_name
                        namespace = "default"
                    }
                    spec = {
                        clusterName = "default"
                        namespace = "holmes"
                        labels = {
                            "hops.ops.com.ai/e2etest" = "true"
                            "hops.ops.com.ai/test-run" = _now
                        }
                        helmProviderConfigRef = {
                            name = "default"
                            kind = "ProviderConfig"
                        }
                        kubernetesProviderConfigRef = {
                            name = "default"
                            kind = "ProviderConfig"
                        }
                        llm = {
                            provider = "anthropic"
                            secretRef = {
                                name = "holmes-llm"
                                key = "api-key"
                            }
                        }
                        gitops.enabled = False
                        observe = {
                            prometheus.enabled = False
                            alertmanager.enabled = False
                            loki.enabled = False
                            tempo.enabled = False
                            kubePrometheusStack.enabled = False
                        }
                        operator.enabled = False
                        remediation.mcp.enabled = False
                        resources = {
                            requests = {cpu = "50m", memory = "512Mi"}
                            limits = {memory = "1Gi"}
                        }
                    }
                }
            ]
        }
    }
]
items = _items
