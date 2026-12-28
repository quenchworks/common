# quench-common

**English** · [العربية](README.ar.md) · [Español](README.es.md)

The shared Helm **library chart** behind the [QuenchWorks](https://github.com/quenchworks) catalog. It's the one place the security baseline is defined, so every app chart inherits the exact same hardening: identical labels, identical pod and container security contexts, and a digest-only image resolver that makes shipping an unpinned image impossible.

<p align="center">
  <a href="https://quench-works.com"><img src="https://raw.githubusercontent.com/quenchworks/.github/main/profile/assets/demo.gif" alt="QuenchWorks in a terminal: run a hardened image, verify it with cosign, deploy the Helm chart, and watch the pod reach Running." width="760"></a>
</p>

Harden it once here, and every chart in the catalog moves together.

Published as an OCI artifact and consumed by the charts in [quenchworks/charts](https://github.com/quenchworks/charts):

```
oci://ghcr.io/quenchworks/charts/quench-common
```

## How charts depend on it

```yaml
# Chart.yaml
dependencies:
  - name: quench-common
    version: 0.0.16
    repository: oci://ghcr.io/quenchworks/charts
```

## What it provides

- **Naming and labels**: `quench-common.fullname` / `name` / `labels` / `selectorLabels`, consistent across the whole catalog.
- **The digest-first image resolver**: `quench-common.image` resolves an image by `repository@sha256:digest` whenever a digest is set, so chart defaults are always pinned. A tag (`repository:tag`) is used only when the user empties `image.digest` to run their own image; with neither set, the render fails.
- **Hardened pod security context**: `quench-common.podSecurityContext` sets `runAsNonRoot`, uid/gid/fsGroup 1001, seccomp `RuntimeDefault`.
- **Hardened container security context**: `quench-common.containerSecurityContext` sets a read-only root filesystem, no privilege escalation, drop ALL capabilities.
- **A shared knob surface**: the override points every chart exposes the same way, including scheduling, probes, extra env/volumes/volumeMounts, init containers, sidecars, lifecycle hooks, and security-context overrides.

### Shared objects (0.0.3+)

Five families of manifest that were near-identical in every chart now render from here. A chart adopts one with a single line, e.g. `templates/rbac.yaml` containing `{{- include "quench-common.rbac" . }}`.

| helper | renders | opt-in via |
| --- | --- | --- |
| `quench-common.ingress` | `Ingress` | `ingress.enabled` (**default false**) |
| `quench-common.serviceAccount` | `ServiceAccount` | `serviceAccount.create` |
| `quench-common.rbac` | `Role` + `RoleBinding`, optionally `ClusterRole` + `ClusterRoleBinding` | `rbac.create` |
| `quench-common.pdb` | `PodDisruptionBudget` | `podDisruptionBudget.enabled` |
| `quench-common.tls.resources` | self-signed TLS `Secret` or cert-manager `Certificate` (nothing for `tls.existingSecret`) | `tls.enabled` (**default false**) |
| `quench-common.hpa` | `HorizontalPodAutoscaler` | `autoscaling.enabled` |
| `quench-common.networkPolicy` | `NetworkPolicy` | `networkPolicy.enabled` |

Which manifests moved here was decided by measuring the catalog, not by taste. Grouping all 138 charts by rendered shape: `serviceaccount.yaml` 117/132 identical, `poddisruptionbudget.yaml` 105/123, `rbac.yaml` 104/123, `hpa.yaml` 20/23. `networkpolicy.yaml` produced 91 distinct shapes because every app allows different ports, so its helper takes them from values instead of fixing them. `service.yaml` produced 98 distinct shapes from 128 charts and deliberately stays per-chart: the port list is the application's identity, so a helper would need as much configuration as the manifest it replaced.

Every helper is built to be overridden rather than fought:

- `extraLabels` and `annotations` on each object.
- **Ingress**: multi-host, per-host `paths` (a host with no `paths` gets one `/` `Prefix`), `pathType`, TLS list, and `className` omitted entirely when unset so the cluster default applies. The backend port resolves from `ingress.servicePort`, then `service.port`, `service.ports.http` / `.https`, `service.httpPort`, `service.httpsPort` and `service.apiPort`, the four service shapes the catalog actually uses (63 charts, 14, 4 and 2 respectively). It refuses to render an Ingress with no rules, and refuses to guess a port it cannot resolve.
- **RBAC**: `rbac.rules` (default **empty**, so nothing is granted implicitly), plus `rbac.clusterScoped` with `rbac.clusterRules`. The `ClusterRoleBinding` name carries the namespace, because cluster-scoped names are global and two releases in different namespaces would otherwise fight over one object.
- **PDB**: one Pod may leave at a time (`maxUnavailable: 1`), unless you set `minAvailable` *or* `maxUnavailable`; `unhealthyPodEvictionPolicy`, or override the whole `spec`.
- **HPA**: `targetKind` / `targetName` (so a StatefulSet chart can scale itself), `behavior`, CPU and/or memory targets, or a fully custom `metrics` list.
- **TLS** (app-native): the chart serves TLS on its own listener with the certificate mounted at `/tls` (`tls.crt`, `tls.key`, `ca.crt`). The first source set wins: `tls.existingSecret`, then `tls.certManager` (an `issuerRef` is required), else a Helm-generated CA and certificate that `lookup` keeps across upgrades. Nonroot containers cannot bind 443, so an HTTP app listens on 8443 and its Service publishes `service.httpsPort` (443); protocol apps keep their own port. The chart wires the app's TLS flags, probe scheme and NetworkPolicy port itself.
- **NetworkPolicy**: `ingressPorts`, `extraFrom` peers (namespace selector, ipBlock), wholesale `ingress` / `egress` rule lists, and `denyAllEgress`.

Ingress is only adopted by charts that serve HTTP. An `Ingress` is an HTTP router, so it cannot front PostgreSQL, Redis, Kafka or etcd, expose those with `service.type=LoadBalancer` or the ingress controller's TCP passthrough. Shipping an `ingress.enabled` flag that silently did nothing would be worse than not having one.

### Layout

One concern per file, so a chart author can read one thing at a time:

| file | provides |
| --- | --- |
| `_names.tpl` | `name`, `fullname` (`nameOverride`, `fullnameOverride`) |
| `_labels.tpl` | `labels`, `podTemplateLabels`, `commonAnnotations` |
| `_selector-labels.tpl` | `selectorLabels`, `selectorLabelsBase`: **read it before adding any** |
| `_image.tpl` | `image` (digest first, tag only with an empty digest), `imagePullSecrets` |
| `_security.tpl` | `podSecurityContext`, `containerSecurityContext` |
| `_pod.tpl` | pod-spec knobs: `podSpecFields`, `probe`, env, volumes, init containers, sidecars, lifecycle hooks, command, args |
| `_serviceaccount.tpl` | `serviceAccountName`, `serviceAccount` |
| `_rbac.tpl` | `rbac` |
| `_pdb.tpl` | `pdb`, `pdbLimit` |
| `_hpa.tpl` | `hpa` |
| `_networkpolicy.tpl` | `networkPolicy` |
| `_ingress.tpl` | `ingress` |
| `_tls.tpl` | `tls.resources`, `tls.secretName`, `tls.volume`, `tls.volumeMount`, `tls.dnsNames` |

`_helpers.tpl` now defines nothing; it is the index of the files above.

### Label and naming knobs

| value | applies to | safe to change later? |
| --- | --- | --- |
| `nameOverride` / `fullnameOverride` | object names | no (renames objects) |
| `partOf` | `app.kubernetes.io/part-of` on every object | yes |
| `commonLabels` | every object's metadata | **yes** |
| `commonAnnotations` | every object's metadata | **yes** |
| `podLabels` | the pod template only | **yes** |
| `selectorLabels` | the workload selector **and** pod template | **NO: immutable** |

`spec.selector` is immutable on Deployment, StatefulSet, DaemonSet and Job. Adding a selector label to a release that already exists makes every later `helm upgrade` fail with `field is immutable`, and the only way out is deleting and recreating the workload. So use `commonLabels` or `podLabels` for anything you just want to query on, and reach for `selectorLabels` only when a label must genuinely participate in pod selection, set before the first install. `selectorLabelsBase` gives the two standard selector labels without the additions, for templates that must keep matching a workload created before any were added.

`partOf` exists because an application can *require* a particular value: Argo CD's settings manager only sees ConfigMaps and Secrets labelled `app.kubernetes.io/part-of=argocd`, so with the catalog default its own configuration is invisible and every component dies on `configmap "argocd-cm" not found`.

`image.registry` is optional and only prepended when set, so an air-gapped mirror can be pointed at without rewriting every `repository`. `imagePullSecrets` accepts plain strings or `{name: ...}` maps.

## Versioning

Patch-bump the chart `version` on every change, and never overwrite a published version. App charts then move to the new version on their next release. This is a library chart, so there's nothing to `helm install` directly.

## Release

Pushing to `main` runs `.github/workflows/release-common.yml`: lint, render five real consumer charts (dex, vault, xyops, quickwit, uptime-kuma) against the new library, package, push the OCI chart to GHCR, and cosign-sign it (keyless). Run the same check locally with `make test` (expects the charts repo at `../charts`; set `CHARTS=` otherwise).

## License

MIT.
