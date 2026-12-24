{{/*
PodDisruptionBudget.

Centralised on evidence: 105 of the 123 charts that ship a PDB had a byte-identical
copy of this manifest.

Flexible on purpose -- minAvailable OR maxUnavailable (mutually exclusive in the API,
so only one is emitted), unhealthyPodEvictionPolicy, extraLabels/annotations, extra
selector labels, or a wholesale `spec` override when an app needs something this does
not express.
*/}}

{{- define "quench-common.pdb" -}}
{{- $p := .Values.podDisruptionBudget | default dict -}}
{{- if $p.enabled -}}
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {{ include "quench-common.fullname" . }}
  labels:
    {{- include "quench-common.labels" . | nindent 4 }}
    {{- with $p.extraLabels }}{{- toYaml . | nindent 4 }}{{- end }}
  {{- with $p.annotations }}
  annotations:
    {{- toYaml . | nindent 4 }}
  {{- end }}
spec:
  {{- with $p.spec }}
  {{/* wholesale override */}}
  {{- toYaml . | nindent 2 }}
  {{- else }}
  {{- include "quench-common.pdbLimit" $p | nindent 2 }}
  selector:
    matchLabels:
      {{- include "quench-common.selectorLabels" . | nindent 6 }}
      {{- with $p.extraSelectorLabels }}{{- toYaml . | nindent 6 }}{{- end }}
  {{- with $p.unhealthyPodEvictionPolicy }}
  unhealthyPodEvictionPolicy: {{ . }}
  {{- end }}
  {{- end }}
{{- end -}}
{{- end -}}

{{/*
minAvailable or maxUnavailable (the API takes only one), from a podDisruptionBudget values block. With neither set, one
Pod may leave: right for any number of Pods. A default of minAvailable: 1 would keep a single Pod on its node for ever,
and with it `kubectl drain`. maxUnavailable: 0 does that on purpose.
Usage: {{- include "quench-common.pdbLimit" .Values.podDisruptionBudget | nindent 2 }}
*/}}
{{- define "quench-common.pdbLimit" -}}
{{- $unset := list "" "<nil>" -}}
{{- if not (has (toString .maxUnavailable) $unset) -}}
maxUnavailable: {{ .maxUnavailable }}
{{- else if not (has (toString .minAvailable) $unset) -}}
minAvailable: {{ .minAvailable }}
{{- else -}}
maxUnavailable: 1
{{- end -}}
{{- end -}}
