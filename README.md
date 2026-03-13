# HTTPBin Helm Chart for Amazon EKS

## Overview

This repository contains a Helm chart to deploy `kennethreitz/httpbin:latest` to Kubernetes in a production-oriented way, targeting an Amazon EKS environment.

The goal of this solution is not just to make the application run, but to package it in a way that reflects common production concerns such as availability, health checking, controlled rollout behavior, autoscaling, and secure external exposure through an ingress.

The chart includes the following Kubernetes resources:

- `Deployment`
- `Service`
- `HorizontalPodAutoscaler`
- `Ingress`
- `PodDisruptionBudget`
- `NetworkPolicy`
- `ServiceAccount`

---

## Solution Summary

The application is deployed as a stateless workload behind a `ClusterIP` service and exposed externally via an ingress with TLS termination.  
The deployment uses multiple replicas, health probes, resource requests and limits, and rolling update settings to reduce disruption during releases.  
Basic elasticity is provided with an HPA, while availability during voluntary disruptions is improved with a PodDisruptionBudget.

This solution is intentionally pragmatic: it focuses on strong defaults and clear reasoning rather than unnecessary complexity.

---

## Architecture Decisions

### 1. Workload Type: Deployment

I used a `Deployment` because `httpbin` is a stateless HTTP application and does not require:

- stable network identity,
- ordered startup/shutdown,
- or persistent storage.

A `StatefulSet` would add complexity without providing value for this use case.

---

### 2. Replicas and Availability

The chart defaults to **2 replicas**.

This provides a minimum level of redundancy so that:
- traffic can continue if one pod is restarted or becomes unhealthy,
- rolling updates can happen with reduced disruption,
- and the application is less vulnerable to single-pod failure.

For a small HTTP service, 2 replicas is a reasonable starting point. In a real production environment, replica count should ultimately be driven by traffic patterns, SLOs, and failure-domain requirements.

---

### 3. Health Checks

Both readiness and liveness probes use:

- `GET /get`

This is based on the assignment guarantee that `/get` returns HTTP 200.

#### Why readiness probe?
The readiness probe ensures traffic is only sent to pods that are able to serve requests successfully.

#### Why liveness probe?
The liveness probe helps Kubernetes recover from a stuck or unhealthy container by restarting it.

#### Trade-off
Using `/get` is acceptable for this assignment, but in a real service I would strongly prefer a dedicated health endpoint, because:
- business endpoints can succeed even when the app is partially unhealthy,
- they may become slower or more expensive over time,
- and a dedicated health route is easier to evolve safely.

---

### 4. Resource Requests and Limits

The deployment defines CPU and memory requests/limits:

- **Requests**
  - CPU: `100m`
  - Memory: `128Mi`

- **Limits**
  - CPU: `300m`
  - Memory: `256Mi`

These values are intentionally conservative defaults for a lightweight HTTP service.

#### Why define them?
Requests and limits are important because they:
- help the scheduler place pods correctly,
- prevent noisy-neighbor effects,
- and provide a baseline for autoscaling decisions.

#### Trade-off
These values are not benchmark-based. In a real environment, I would tune them using actual runtime metrics such as:
- average and peak CPU consumption,
- memory behavior under load,
- p95/p99 latency,
- and pod restart history.

---

### 5. Service Design

The application is exposed internally with a `ClusterIP` service.

This is the right default because:
- pod IPs are ephemeral,
- the service gives a stable internal endpoint,
- and external traffic should be handled by the ingress layer rather than exposing the deployment directly.

---

### 6. Autoscaling

The chart includes a `HorizontalPodAutoscaler` using:
- CPU utilization
- Memory utilization

Default settings:
- `minReplicas: 2`
- `maxReplicas: 5`
- CPU target: `70%`
- memory target: `80%`

#### Why HPA?
Even for a simple HTTP service, traffic can fluctuate. HPA provides a basic elasticity mechanism so the workload can scale out under load and scale back when demand drops.

#### Trade-off
HPA works best when:
- requests/limits are defined properly,
- the application scales horizontally,
- and the cluster has metrics available.

Because traffic characteristics are unknown here, these are reasonable starter thresholds rather than production-tuned numbers.

---

### 7. Ingress and TLS

For external access, I used an `Ingress` and assumed an EKS environment with the **AWS Load Balancer Controller**.

TLS is terminated at the load balancer using an ACM certificate.

#### Why this approach?
For EKS, this is a practical and AWS-native design because it:
- integrates cleanly with AWS networking,
- supports managed TLS via ACM,
- avoids manually exposing node ports,
- and is a common production pattern on AWS.

#### Traffic flow
Client → AWS Load Balancer → Kubernetes Service → Pods

#### Trade-off
In this design, TLS terminates at the ingress/load balancer and traffic to the backend pods remains HTTP.

That is often acceptable for internal cluster traffic, but if stricter security requirements existed, I would consider:
- re-encrypting traffic to the backend,
- service mesh-based mTLS,
- or application-level TLS.

---

### 8. PodDisruptionBudget

The chart includes a `PodDisruptionBudget` with:

- `minAvailable: 1`

#### Why include it?
This helps protect availability during **voluntary disruptions**, such as:
- node draining,
- cluster upgrades,
- or manual eviction operations.

Without a PDB, both replicas could potentially be disrupted at the same time, causing avoidable downtime.

#### Trade-off
A PDB does not protect against all failures. It mainly protects against controlled disruptions, not sudden node crashes or application bugs.

---

### 9. NetworkPolicy

The chart also includes a basic `NetworkPolicy`.

The purpose is to show an awareness of workload isolation and traffic control beyond just getting the app running.

#### Why include it?
In production, network policies are useful for reducing unnecessary east-west traffic and limiting which workloads can communicate with the application.

#### Trade-off
This policy is intentionally simple because the assignment does not provide full cluster networking details.  
In a real environment, I would refine it based on:
- the ingress controller namespace,
- required downstream dependencies,
- DNS access needs,
- and the actual CNI/plugin behavior in the cluster.

---

## Deployment Behavior

The deployment uses a rolling update strategy configured to reduce disruption:

- `maxUnavailable: 0`
- `maxSurge: 1`

This means Kubernetes will try to bring up a new pod before terminating an existing one, which is a reasonable default for user-facing HTTP traffic.

This works well together with:
- multiple replicas,
- readiness probes,
- and a PodDisruptionBudget.

---

## Security Considerations

This solution includes some basic production-minded controls, but it is not a fully hardened setup.

### Included
- controlled ingress exposure
- TLS at the edge
- network policy support
- dedicated service account
- resource constraints

### Not fully hardened yet
For a real production deployment, I would also review or improve:
- non-root execution
- read-only root filesystem if supported
- dropping Linux capabilities
- image pinning by digest
- vulnerability scanning in CI
- secrets handling and rotation
- RBAC scoping if the workload requires Kubernetes API access

One important note: the provided image may not support all hardening options cleanly, so I avoided over-claiming security settings that were not validated.

---

## Assumptions

This solution assumes the following exist in the target cluster/environment:

- Amazon EKS is already provisioned
- AWS Load Balancer Controller is installed
- an ACM certificate already exists for the chosen hostname
- `metrics-server` or equivalent metrics pipeline is available for HPA
- the cluster enforces `NetworkPolicy`
- DNS for the chosen host is configured appropriately

These assumptions are reasonable because the assignment focuses on the application deployment layer, not full platform provisioning.

---

## Engineering Trade-offs

This solution is intentionally scoped to the assignment and makes a few pragmatic trade-offs:

1. **Image tag uses `latest`**  
   This follows the assignment input, but in production I would pin the image to an immutable version or digest to ensure predictable deployments and rollback behavior.

2. **No topology spread constraints or pod anti-affinity**  
   These would improve resilience across nodes or availability zones, but were not strictly necessary for a concise solution.

3. **No startup probe**  
   The container is expected to start quickly, so readiness/liveness were sufficient for this case.

4. **No CI/CD pipeline included**  
   The assignment focuses on the Helm chart itself. In production, I would add linting, validation, security scanning, and deployment promotion workflows.

5. **NetworkPolicy is intentionally generic**  
   A tighter policy would require more knowledge of the cluster networking model and allowed traffic sources.

---

## What I Would Improve for a Real Production System

If this were being prepared for long-term production use, I would extend it with:

- image pinning by digest
- topology spread constraints or pod anti-affinity
- stricter container `securityContext`
- separate values files for dev/staging/prod
- Helm schema validation
- CI checks such as:
  - `helm lint`
  - template validation
  - policy checks
  - image scanning
- monitoring and alerting
- log aggregation and dashboards
- DNS automation
- WAF integration if internet-facing
- stronger ingress restrictions and rate limiting
- clearer SLO/error-budget expectations

---

## Example Installation

```bash
helm upgrade --install httpbin ./charts/httpbin \
  --namespace httpbin \
  --create-namespace