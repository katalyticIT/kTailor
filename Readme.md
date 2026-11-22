
# kTailor

kTailor is a lightweight and blazing-fast Kubernetes Mutating Webhook that dynamically modifies
Deployments on the fly. By utilizing simple, reusable YAML templates stored in ConfigMaps,
it effortlessly injects sidecars, environment variables, or volumes
_without requiring changes to the original source manifests_.

Try kTailor online for free at [killercoda.com](https://killercoda.com/ktailor-demo)
and visit the [ktailor.dev](https://www.ktailor.dev/) documentation webpage.

![kTailor a suit for your container](img/kTailor_made_suit.png "kTailor tailors a custom-made suit for your container.")

## Introduction

In modern Kubernetes environments, developers often need to inject standard infrastructure components (like monitoring sidecars, proxy configurations, or specific environment variables) into their applications. Instead of cluttering every single Deployment manifest, **kTailor** centralizes these modifications.

kTailor follows the **KISS principle** (Keep It Smart & Simple). It is designed to be:
* **Small & Fast:** Written in Go, it utilizes an efficient In-Memory Informer Cache to observe templates. It introduces near-zero latency to your deployment process.
* **Efficient:** It only targets Deployments carrying a specific trigger label and skips everything else.
* **Easy to Use:** Templates are written in plain Kubernetes-like YAML. No complex programming or policy languages are required.

**When NOT to use kTailor:**
If you need highly complex policy enforcement, conditional logic, or want to mutate/validate a wide variety of Kubernetes resources beyond standard Deployments, kTailor might be too simple for your use case. In those scenarios, we highly recommend looking into established policy engines like [Kyverno](https://kyverno.io/) or [OPA Gatekeeper](https://openpolicyagent.org/docs/latest/kubernetes-introduction/).

For documentation, visit the [ktailor.dev](https://www.ktailor.dev/) webpage.

Installation instructions are documented in the file [Installation.md](Installation.md).


## How it Works: Templates & Triggering

### Template Management via ConfigMaps
To maximize robustness and integrate seamlessly with GitOps workflows, kTailor templates are managed entirely as standard Kubernetes `ConfigMaps`. 

For the internal Informer Cache to discover a template, the ConfigMap **must** have the following label:
```yaml
labels:
  ktailor.dev/template: "true"
```
The actual template YAML is simply placed inside the `data` section under the generic `template` key.

### Template Structure
A kTailor template consists of different modification segments:
* `modifyContainers`: Alters existing containers. Supports three operations:
  * `insertIfNotExists`: Adds the value only if the key is entirely missing.
  * `insertOrOverwrite`: Adds the value or overwrites an existing one.
  * `setOrAppend`: Adds the value or appends it to an existing one (e.g., merging strings with a colon delimiter).
  * `remove`: Remove env variables or volumeMounts.
* `addInitContainers`: Injects completely new InitContainers.
* `addContainers`: Injects completely new sidecar containers.
* `addVolumes`: Attaches new volumes to the Pod spec.

### Triggering the Webhook (`local` vs. `central`)
To instruct kTailor to modify a Deployment, you add the `ktailor.dev/fit` label to your Deployment manifest. The value format is `<scope>.<templateName>`.

* **`central.my-template`**: kTailor looks for the ConfigMap `my-template` in its **own namespace** (usually `ktailor`). These are globally managed by cluster administrators.
* **`local.my-template`**: kTailor looks for the ConfigMap in the **Deployment's namespace**. This allows application developers to write and manage their own templates.

Example:
```
kubectl label --overwrite deployment myapp ktailor.dev/fit="local.ktlr-proxy-tmpl"
```

**Security Note:** If security takes precedence over developer convenience (to prevent privilege escalation via local namespaces), cluster administrators can disable local templates by setting `allowCustomTemplates: false` in the `ktailor-config` ConfigMap.

## Examples

Here are two practical examples of what you can achieve with kTailor.

### 1. The `insert-env` Example
A basic central template to inject an environment variable into an existing container.

**The Template (deployed in the `ktailor` namespace):**
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: ktailor-test
  namespace: ktailor
  labels:
    ktailor.dev/template: "true"
data:
  template: |
    kind: ktailor-template
    modifyContainers:
      insertOrOverwrite:
        env:
          - name: KTAILORTEST
            value: "Env set by central kTailor template."
```

**The Deployment (deployed anywhere):**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ktailor-insert-env
  labels:
    ktailor.dev/fit: "central.ktailor-test"
spec:
  # ... standard deployment spec ...
```
When this deployment is applied, kTailor intercepts it and injects the `KTAILORTEST` environment variable before the Pod is created.

### 2. The `timetravel` Example (Advanced)
This is a classic infrastructure hack. It utilizes the `libfaketime` library to manipulate the system time for a specific container *without changing the actual node time*.

This template performs three actions at once:
1. It adds an `emptyDir` shared volume.
2. It injects an `InitContainer` that copies the `libfaketime.so` binary into the shared volume.
3. It modifies the main container to mount the shared volume and sets the `LD_PRELOAD` and `FAKETIME` environment variables to activate the time manipulation.

**The Template (`lft-plus222d`):**
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: lft-plus222d
  namespace: ktailor
  labels:
    ktailor.dev/template: "true"
data:
  template: |
    kind: ktailor-template
    modifyContainers:
      insertIfNotExists:
        volumeMounts:
          - name: shared-lft-volume
            mountPath: /lft_volume
      insertOrOverwrite:
        env:
          - name: FAKETIME
            value: "+222d"
      setOrAppend:
        env:
          - name: LD_PRELOAD
            value: "/lft_volume/libfaketime.so.1"
    
    addInitContainers:
      - name: inject-libfaketime
        image: katalytic/libfaketime_init:1.0
        env:
          - name: LFT_DESTPATH
            value: /lft_volume
        volumeMounts:
        - name: shared-lft-volume
          mountPath: /lft_volume
          
    addVolumes:
      volumes:
        - name: shared-lft-volume
          emptyDir: {}
```
By simply adding `ktailor.dev/fit: "central.lft-plus222d"` to any Deployment, the application inside will instantly believe it is running 222 days in the future, completely abstracting the complex volume and init-container logic away from the developer.

## Online demo

You can try kTailor for free at [killercoda.com](https://killercoda.com/ktailor-demo): The scenario spawns a small one-node kubernetes cluster and installs the webhook along with two small demo applications.

## Troubleshooting

### Openshift CA
When running on OpenSHift, kTailor needs to have a certificate injected that's generated by the cluster-internal
issuer. Use the following commands to check if everything's allright.

*Check the generated TLS secret and certificate details*
```bash
oc get secret ktailor-webhook-certs -n ktailor -o jsonpath='{.data.tls\.crt}' \
  | base64 -d \
  | openssl x509 -noout -subject -issuer -ext subjectAltName -dates
```
The output should show the internal signer `CN=openshift-service-serving-signer@...`
and the DNS entries `DNS:ktailor.ktailor.svc` and `DNS:ktailor.ktailor.svc.cluster.local`.

*Check the injected caBundle*
```bash
oc get mutatingwebhookconfiguration ktailor -o jsonpath='{.webhooks[0].clientConfig.caBundle}' \
  | base64 -d \
  | openssl x509 -noout -subject -dates
```
The subject issued by the CA bundle should be `CN=openshift-service-serving-signer@...`
and the command does not abort due to empty data.

*Test the TLS-Handshake*
```bash
oc run curl-test --rm -i --restart=Never -n ktailor \
  --image=registry.access.redhat.com/ubi9/ubi-minimal:latest -- \
  curl -v --cacert /var/run/secrets/kubernetes.io/serviceaccount/service-ca.crt \
  https://ktailor.ktailor.svc/mutate
```
curl should establish the TLS connection without any SSL issues, and the HTTP headers
(GET /mutate HTTP/2, etc.) should be visible in the output.

*Test the healthz checkpoints*
```bash
oc run curl-test --rm -i --restart=Never -n ktailor \
   --image=registry.access.redhat.com/ubi9/ubi-minimal:latest \
   --  curl -k -i https://ktailor.ktailor.svc/healthz
```
This should give a http response and finally an 'ok'.


## Acknowledgements
A quick note: AI tools were used to assist in the coding and documentation of this project.

