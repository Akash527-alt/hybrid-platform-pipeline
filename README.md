# Hybrid Platform Pipeline

The CI/CD part of the **Hybrid Cloud Deployment Platform**. This repository holds everything Jenkins needs to build and deploy an application:

- `Jenkinsfile`: the pipeline
- `terraform/`: one module per cloud provider
- `vagrant/Vagrantfile`: a hypervisor option for private deployments

The web UI, the REST API and the Jenkins image are in the main repository, [`hybrid-cloud-platform`](https://github.com/Akash527-alt/hybrid-cloud-platform). The architecture diagram and the full setup guide are there too.

## How it is used

A Jenkins job (`sample-app-pipeline`) is configured as **Pipeline script from SCM**, pointing at this repository (branch `main`, script path `Jenkinsfile`). The platform's API starts the job with parameters. Nothing is copied into the application being deployed: the pipeline clones the application's own repository into an `app/` folder during the build.

```
Jenkins job  >  Jenkinsfile (this repo)  >  clones the user's app repo into app/
                                          >  private: Docker container + firewall
                                          >  public:  Terraform module from terraform/
```

## Repository layout

```
Jenkinsfile
.gitignore
terraform/
  aws-ec2/       EC2 instance + security group
  aws-lambda/    Lambda function + public URL
  azure/         VM + network security group
  gcp/           VM + firewall (written, untested)
  oracle/        design stub
vagrant/Vagrantfile
```

## Stages

| Stage | Runs for | What it does |
|---|---|---|
| Validate | all | Checks the ports and blocks reserved ones (8080, 8082, 5173, 50000) |
| Checkout | all | Loads this repo, then clones the application repo (and branch) into `app/` |
| Prepare Dockerfile | all | Uses the application's Dockerfile or generates one |
| Build image | all | `docker build` |
| Deploy | private | Removes any container using the host port, starts the new one |
| Health check | private | Waits 15 seconds, fails the build and prints the logs if the container stopped |
| Firewall | private | Builds an `iptables` script from the rules and applies it in the container's network |
| Terraform | public | `init` and `validate` for the chosen module. For AWS it also runs `apply` (or `destroy`) against LocalStack. |

## Parameters

| Parameter | Values | Meaning |
|---|---|---|
| `DEPLOY_TYPE` | `private`, `public` | Where to deploy |
| `CLOUD` | `none`, `aws`, `azure`, `gcp`, `oracle` | Public cloud provider |
| `COMPUTE` | `ec2`, `lambda` | AWS compute type |
| `HYPERVISOR` | `docker`, `wsl2`, `virtualbox`, `hyperv`, `kvm`, `vmware` | Private hypervisor option (only Docker runs, the others fall back to Docker) |
| `HOST_PORT` | number | Port on the host machine |
| `APP_PORT` | number | Port the application listens on inside its container |
| `REPO_URL` | https URL or empty | Application repository (empty = the sample app) |
| `BRANCH` | name or empty | Branch to build (empty = default branch) |
| `FIREWALL_RULES` | `protocol\|port\|cidr;...` | For example `tcp\|8081\|0.0.0.0/0` |
| `TF_ACTION` | `apply`, `destroy` | Terraform action for public AWS deployments |

When a parameter is added or renamed in the `Jenkinsfile`, click **Build Now** once in Jenkins, so it reads the new definition.

## Dockerfile generation

If the application has no Dockerfile, the **Prepare Dockerfile** stage writes one:

| Found in the application | Result |
|---|---|
| `Dockerfile` | Used as it is |
| `pom.xml` | Maven build on Java 21, runs the jar, `SERVER_PORT` set to `APP_PORT` |
| `package.json` with `react-scripts` or `vite` | Builds the app and serves the static files on `APP_PORT` |
| `package.json` with a `start` script | `npm install`, `npm start`, `PORT` set to `APP_PORT` (Next.js is built first) |
| anything else | The build fails with a message asking for a Dockerfile |

## Firewall rules

Rules arrive as `FIREWALL_RULES`, entries of `protocol|port|cidr` separated by `;`. Every field is validated again in the pipeline before it is used.

- **Private:** the Firewall stage writes `firewall.sh` (saved as a build artifact) with a default-deny `iptables` policy and one allow line per rule, and runs it in the application container's network. If it cannot be applied, the stage is marked unstable and the app stays reachable.
- **Public:** the Terraform stage writes `terraform/<module>/terraform.tfvars.json` with the rules, and each module turns them into security group (AWS) or network security group (Azure) rules.

## Terraform modules

| Module | Resources | Status |
|---|---|---|
| `aws-ec2` | Security group from the firewall rules, EC2 instance with a start-up script that runs a container | Applied against LocalStack |
| `aws-lambda` | IAM role, Lambda function, public function URL | Applied against LocalStack |
| `azure` | Resource group, network, public IP, network security group, Linux VM | Validated only |
| `gcp` | Firewall rule, Compute Engine VM | Written, untested |
| `oracle` | Mapping of the rules to Oracle's format | Design stub |

All modules accept `firewall_rules` (a list of protocol, port and source CIDR). The AWS modules also accept `use_localstack` and `localstack_endpoint`. From inside Jenkins, LocalStack is reached at `http://host.docker.internal:4566`.

### Check a module without any cloud account

```powershell
cd terraform\azure
terraform init -backend=false
terraform validate
```

### Run an AWS module by hand against LocalStack

```powershell
cd terraform\aws-lambda
terraform init
terraform apply -auto-approve -var "use_localstack=true"
terraform destroy -auto-approve -var "use_localstack=true"
```

For `aws-ec2`, also pass an image id that LocalStack knows, for example `-var "ami_id=ami-df5de72bdb3b"`. List the available ones with `docker exec localstack awslocal ec2 describe-images`.

Resources created by hand are unknown to the pipeline's Terraform state, so create and remove them either always by hand or always through Jenkins.

### Adding another cloud

1. Create `terraform/<name>/` with a `firewall_rules` variable (same shape as in the other modules).
2. Add the folder to the `modules` map in the **Terraform** stage of the `Jenkinsfile`.
3. Add the provider name to the `CLOUD` choices.
4. Push, then click **Build Now** in Jenkins.

## Hypervisor option (Vagrant)

`vagrant/Vagrantfile` creates an Ubuntu VM with Docker and a `ufw` firewall built from `FIREWALL_RULES`, on VirtualBox, Hyper-V, KVM (libvirt) or VMware. It has **not** been run in this project. Jenkins runs in a container and cannot start VMs on the host, so a live run needs a Jenkins agent on the host machine. To try it by hand:

```powershell
cd vagrant
$env:HOST_PORT = "9090"
$env:APP_IMAGE = "nginxdemos/hello"
vagrant up --provider=virtualbox
```

## Requirements

- Jenkins with the Docker CLI and Terraform installed (see `jenkins/Dockerfile` in the main repository)
- Access to the host's Docker (the Docker socket is mounted into the Jenkins container)
- LocalStack running on the host for public AWS deployments
- Public application repositories only

## Security notes

- No secrets are stored in this repository. Jenkins credentials and the LocalStack token live outside it.
- `.gitignore` keeps `.terraform/`, state files and the generated `terraform.tfvars.json` out of Git. The `.terraform.lock.hcl` files are committed on purpose, to pin provider versions.
- User-supplied values (repository URL, branch, ports, firewall fields) are checked with strict patterns before they reach a shell command.

## Known limitations

- AWS targets run on LocalStack, not on a real account. The EC2 instance is a mock and no application runs on it. The Lambda function is a demo function.
- Azure is validated but never applied. GCP is untested and Oracle is a design stub.
- Only Docker runs as a private target. The Vagrantfile is not tested.
- Jenkins runs as root with the Docker socket mounted, which is suitable only for a development machine.

## Related repositories

- [`hybrid-cloud-platform`](https://github.com/Akash527-alt/hybrid-cloud-platform): UI, API, Jenkins image, full documentation
- [`sample-app`](https://github.com/Akash527-alt/sample-app): the default demo application
