{{/*
Image resolution. Charts ship QuenchWorks images pinned by repository and digest; a user can
point the same chart at their own image.
*/}}

{{/*
Resolve the image. A set digest always wins (repo@digest, any image.tag ignored), so chart
defaults stay pinned. A tag is used only when image.digest is explicitly emptied, the
bring-your-own-image case:
  --set image.repository=team/app --set image.tag=1.2.3 --set image.digest=
registry is optional and only prepended when set, so an air-gapped mirror can be pointed at
without rewriting every repository string.
*/}}
{{- define "quench-common.image" -}}
{{- $repo := required "image.repository is required" .Values.image.repository -}}
{{- $ref := "" -}}
{{- if .Values.image.digest -}}
{{- $ref = printf "@%s" .Values.image.digest -}}
{{- else if .Values.image.tag -}}
{{- $ref = printf ":%s" (toString .Values.image.tag) -}}
{{- else -}}
{{- fail "image.digest or image.tag is required (charts pin QuenchWorks images by digest; for your own image set image.tag and image.digest=\"\")" -}}
{{- end -}}
{{- with .Values.image.registry -}}
{{- printf "%s/%s%s" (trimSuffix "/" .) $repo $ref -}}
{{- else -}}
{{- printf "%s%s" $repo $ref -}}
{{- end -}}
{{- end -}}

{{/*
imagePullSecrets, from image.pullSecrets or the chart-level imagePullSecrets. Accepts
either plain strings or {name: ...} maps, since both spellings are common in the wild.
Emits nothing when none are set.
*/}}
{{- define "quench-common.imagePullSecrets" -}}
{{- $secrets := concat ((.Values.image).pullSecrets | default list) (.Values.imagePullSecrets | default list) -}}
{{- if $secrets }}
imagePullSecrets:
{{- range $secrets }}
{{- if kindIs "string" . }}
  - name: {{ . }}
{{- else }}
  - {{ toYaml . | nindent 4 | trim }}
{{- end }}
{{- end }}
{{- end }}
{{- end -}}
