{{- define "httpbin.name" -}}
httpbin
{{- end }}

{{- define "httpbin.fullname" -}}
{{- printf "%s-%s" .Release.Name (include "httpbin.name" .) | trunc 63 | trimSuffix "-" -}}
{{- end }}

{{- define "httpbin.labels" -}}
app.kubernetes.io/name: {{ include "httpbin.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ .Chart.Name }}-{{ .Chart.Version | replace "+" "_" }}
{{- end }}

{{- define "httpbin.serviceAccountName" -}}
{{- if .Values.serviceAccount.create -}}
{{ default (include "httpbin.fullname" .) .Values.serviceAccount.name }}
{{- else -}}
{{ default "default" .Values.serviceAccount.name }}
{{- end -}}
{{- end }}