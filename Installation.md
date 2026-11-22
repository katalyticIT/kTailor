
# kTailor - Installation

kTailor may be installed
+ [from source](#installing-from-source), building from a docker file
* using a [helm chart](#installation-via-helm-chart) or
* using [yaml files](#installation-from-yaml-files),
where the latter two are pulling a ready-to-go docker image.



## Installation via helm Chart

There's a helm chart in charts/ktailor which can be used to deploy ktailor to Kubernetes or Openshift.
Set the appropriate settings in the values.yaml (esp. certs.provider for cert-manager or the Openshift internal issuer).

### Prerequisites
* A running Kubernetes or OpenShift Cluster.
* On Kubernetes: [cert-manager](https://github.com/cert-manager/cert-manager) installed (required to automatically generate the TLS certificates for the webhook).
On Openshift ktailor will use the internal CA.

### Steps

1. Create a namespace or, if using OpenShift, a project:
   ```bash
   # depending on your platform:
   kubectl create namespace ktailor
   oc new-project ktailor
   ```

2. Install the webhook by using helm:
   ```bash
   # add  --set webhook.enabled=false  to install ktailor
   # w/o activating the webhook yet, e.g. for tests
   helm install ktailor charts/ktailor -n ktailor
   ```


## Installation from yaml files

All the manifests for installation are stored in the folder deploy/.

### Prerequisites
* A running Kubernetes Cluster.
* On Kubernetes: [cert-manager](https://github.com/cert-manager/cert-manager) installed (required to automatically generate the TLS certificates for the webhook).

### Steps
1. Clone the repository and change into its directory:
   ```bash
   git clone https://github.com/katalyticIT/kTailor.git
   cd kTailor
   ```
2. Create the namespace and set the context to it:
   ```bash
   kubectl create namespace ktailor
   kubectl config set-context --current --namespace=ktailor
   ```

3. Create the certificate issuer and the certificate for the webhook:
   ```bash
   kubectl apply -f deploy/certs.yaml
   ```

4. Create serviceAccount, role and rolebinding:
   ```bash
   kubectl apply -f deploy/rbac.yaml
   ```

5. Deploy the webhook with service etc.:
   ```bash
   kubectl apply -f deploy/manifests.yaml
   ```


## Installing from source
Deploying kTailor is streamlined via the included `Makefile`.

### Prerequisites
* A running Kubernetes Cluster.
* [cert-manager](https://github.com/cert-manager/cert-manager) installed (required to automatically generate the TLS certificates for the webhook).
* `docker` installed on your local machine.
* optionally: `go` installed on your machine, if you just want to compile the binary locally.

### Steps

1. **Build the local binary (optional):**
   Run this step only if you want to compile the binary locally. Otherwise proceed to step 2 and use the
   golang docker image.
   ```bash
   make build
   ```
2. **Build and push the Docker image:**
   (This step is alternatively to step 1.) Ensure you adjust the `IMAGE_RGST` and `IMAGE_REPO` variables in the Makefile or pass them as environment variables.
   ```bash
   make docker-build
   make docker-push
   ```
3. **Deploy to Kubernetes:**
   This applies the RBAC roles, TLS certificates, base templates, and the webhook configuration.
   ```bash
   make deploy
   ```

To quickly rebuild the image and restart the pod during development, you can simply
run: `make rollout`. Use `make help` to see all available commands.



## Test after installation
1. Install the kTailor test application:
   ```bash
   kubectl apply -f deploy/template-test.yaml
   ```

2. Check the logs of the test application:
   ```bash
   kubectl logs -n default -l app=ktailor-test
   ```
   It shows the original content of the env variable:
   ```
   2026-08-03 21:23:34+00:00 KTAILORTEST is defined with base value from deployment.
   2026-08-03 21:23:39+00:00 KTAILORTEST is defined with base value from deployment.
   ```

3. Now label the deployment with the kTailor trigger:
   ```bash
   kubectl label --overwrite deployment ktailor-test  ktailor.dev/fit="central.ktailor-test-template" -n default
   ```

4. Check the logs again (see above) and you'll find that the output shows the value which was set by the kTailor template:
   ```
   2026-08-03 21:23:53+00:00 Env set by central kTailor template.
   2026-08-03 21:23:58+00:00 Env set by central kTailor template.
   ```

5. Uninstall the kTailor test application:
   ```bash
   kubectl apply -f deploy/template-test.yaml
   ```

