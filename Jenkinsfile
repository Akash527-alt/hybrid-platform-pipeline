pipeline {
  agent any
  parameters {
    choice(name: 'DEPLOY_TYPE', choices: ['private', 'public'], description: 'Where to deploy')
    choice(name: 'CLOUD', choices: ['none', 'aws', 'azure', 'gcp', 'oracle'], description: 'Public cloud provider')
    choice(name: 'COMPUTE', choices: ['ec2', 'lambda'], description: 'AWS compute type')
    choice(name: 'HYPERVISOR', choices: ['docker', 'wsl2', 'virtualbox', 'hyperv', 'kvm', 'vmware'], description: 'Private hypervisor')
    string(name: 'HOST_PORT', defaultValue: '9090', description: 'Port on the host')
    string(name: 'APP_PORT', defaultValue: '8081', description: 'Port the app listens on inside the container')
    string(name: 'REPO_URL', defaultValue: '', description: 'App repo to build (empty = sample app)')
    string(name: 'BRANCH', defaultValue: '', description: 'Branch to build (empty = default branch)')
    choice(name: 'TF_ACTION', choices: ['apply', 'destroy'], description: 'Terraform action for public AWS deployments')
    string(name: 'FIREWALL_RULES', defaultValue: 'tcp|8081|0.0.0.0/0', description: 'proto|port|cidr separated by ;')
  }
  environment {
    APP = "app-${params.HOST_PORT}"
    LOCALSTACK_URL = 'http://host.docker.internal:4566'   // LocalStack on the host, seen from the Jenkins container
    LOCALSTACK_AMI = 'ami-df5de72bdb3b'                   // Ubuntu 22.04 image id known to LocalStack
    VM_HOST = '192.168.56.10'                             // Vagrant VirtualBox VM private IP
    VM_USER = 'vagrant'
    AZURE_HOST = '20.2.250.42'
    AZURE_USER = 'azureuser'
    AZURE_KEY  = '/var/jenkins_home/.ssh/azure_key'
  }
  stages {
    stage('Validate') {
      steps {
        script {
          if (!(params.HOST_PORT ==~ /\d{4,5}/)) {
            error('HOST_PORT must be a number')
          }
          if (!(params.APP_PORT ==~ /\d{2,5}/)) {
            error('APP_PORT must be a number')
          }
          def reserved = ['8080', '8082', '5173', '50000']
          if (reserved.contains(params.HOST_PORT)) {
            error("Port ${params.HOST_PORT} is reserved for the platform")
          }
        }
      }
    }
    stage('Checkout') {
      steps {
        checkout scm   // the platform repo: Jenkinsfile, terraform/, vagrant/
        script {
          def repo = params.REPO_URL?.trim() ?: 'https://github.com/Akash527-alt/sample-app.git'
          if (!(repo ==~ /^https:\/\/[A-Za-z0-9._:\/-]+$/)) {
            error('REPO_URL must be an https URL')
          }
          def branch = params.BRANCH?.trim()
          if (branch && !(branch ==~ /[A-Za-z0-9._\/][A-Za-z0-9._\/-]*/)) {
            error('Invalid branch name')
          }
          def branchArg = branch ? "--branch ${branch}" : ''
          echo "Cloning ${repo} (${branch ?: 'default branch'})"
          sh "rm -rf app && git clone --depth 1 ${branchArg} ${repo} app"
        }
      }
    }
    stage('Prepare Dockerfile') {
      steps {
        script {
          def springTemplate = '''FROM maven:3.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY . .
RUN mvn -q -DskipTests package
FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
ENV SERVER_PORT=__PORT__
EXPOSE __PORT__
ENTRYPOINT ["java","-jar","app.jar"]
'''
          def nodeTemplate = '''FROM node:22-alpine
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
__BUILD__
ENV PORT=__PORT__
EXPOSE __PORT__
CMD ["npm","start"]
'''
          def spaTemplate = '''FROM node:22-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm install
COPY . .
RUN npm run build && mkdir -p /out && (cp -r dist/. /out/ 2>/dev/null || cp -r build/. /out/)
FROM node:22-alpine
RUN npm install -g serve
COPY --from=build /out /site
ENV PORT=__PORT__
EXPOSE __PORT__
CMD ["sh","-c","serve -s /site -l $PORT"]
'''
          if (fileExists('app/Dockerfile')) {
            echo 'Using the Dockerfile from the repository'
          } else if (fileExists('app/pom.xml')) {
            echo 'No Dockerfile found: detected a Spring Boot (Maven) project, generating one'
            writeFile file: 'app/Dockerfile', text: springTemplate.replace('__PORT__', params.APP_PORT)
          } else if (fileExists('app/package.json')) {
            def pkg = readFile('app/package.json')
            if (pkg.contains('"react-scripts"') || pkg.contains('"vite"')) {
              echo 'No Dockerfile found: detected a React/Vite app, building it and serving the static files'
              writeFile file: 'app/Dockerfile', text: spaTemplate.replace('__PORT__', params.APP_PORT)
            } else if (pkg.contains('"start"')) {
              echo 'No Dockerfile found: detected a Node.js server app, generating one'
              def build = pkg.contains('"next"') ? 'RUN npm run build' : ''
              writeFile file: 'app/Dockerfile', text: nodeTemplate.replace('__BUILD__', build).replace('__PORT__', params.APP_PORT)
            } else {
              error('package.json has no "start" script, so the platform cannot tell how to run it. Add a Dockerfile to the repository.')
            }
          } else {
            error('No Dockerfile found, and this is not a Maven or Node.js project. Add a Dockerfile to the repository.')
          }
        }
      }
    }
    stage('Build image') {
      steps { sh "docker build -t ${env.APP}:${BUILD_NUMBER} app" }
    }
    stage('Deploy') {
      when { expression { params.DEPLOY_TYPE == 'private' } }
      steps {
        script {
          echo "Private deployment, hypervisor option: ${params.HYPERVISOR}"
          if (params.HYPERVISOR == 'virtualbox') {
            withCredentials([file(credentialsId: 'private-vm-ssh-key', variable: 'VM_KEY')]) {
              sh """
                cp "\$VM_KEY" /tmp/vm_key_${BUILD_NUMBER}
                chmod 600 /tmp/vm_key_${BUILD_NUMBER}
                trap 'rm -f /tmp/vm_key_${BUILD_NUMBER}' EXIT
                docker save ${env.APP}:${BUILD_NUMBER} | gzip | ssh -i /tmp/vm_key_${BUILD_NUMBER} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ${env.VM_USER}@${env.VM_HOST} 'gunzip | docker load'
                ssh -i /tmp/vm_key_${BUILD_NUMBER} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ${env.VM_USER}@${env.VM_HOST} '
                  docker rm -f ${env.APP} || true
                  docker ps -q --filter publish=${params.HOST_PORT} | xargs -r docker rm -f
                  docker run -d --name ${env.APP} -p ${params.HOST_PORT}:${params.APP_PORT} ${env.APP}:${BUILD_NUMBER}
                '
              """
            }
          } else {
            if (params.HYPERVISOR != 'docker') {
              echo "Would run 'vagrant up --provider=${params.HYPERVISOR}' using vagrant/Vagrantfile; falling back to Docker for this demo"
            }
            sh """
              docker rm -f ${env.APP} || true
              docker ps -q --filter publish=${params.HOST_PORT} | xargs -r docker rm -f
              docker run -d --name ${env.APP} -p ${params.HOST_PORT}:${params.APP_PORT} ${env.APP}:${BUILD_NUMBER}
            """
          }
        }
      }
    }
    stage('Health check') {
      when { expression { params.DEPLOY_TYPE == 'private' } }
      steps {
        script {
          if (params.HYPERVISOR == 'virtualbox') {
            withCredentials([file(credentialsId: 'private-vm-ssh-key', variable: 'VM_KEY')]) {
              sh """
                sleep 15
                cp "\$VM_KEY" /tmp/vm_key_${BUILD_NUMBER}
                chmod 600 /tmp/vm_key_${BUILD_NUMBER}
                trap 'rm -f /tmp/vm_key_${BUILD_NUMBER}' EXIT
                ssh -i /tmp/vm_key_${BUILD_NUMBER} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ${env.VM_USER}@${env.VM_HOST} '
                  if [ -z "\$(docker ps -q --filter name=^${env.APP}\$ --filter status=running)" ]; then
                    echo "--- the container is not running on VM, last log lines: ---"
                    docker logs --tail 40 ${env.APP}
                    exit 1
                  fi
                  echo "Container is running on VirtualBox VM (${env.VM_HOST}:${params.HOST_PORT})"
                '
              """
            }
          } else {
            sh """
              sleep 15
              if [ -z "\$(docker ps -q --filter name=^${env.APP}\$ --filter status=running)" ]; then
                echo '--- the container is not running, last log lines: ---'
                docker logs --tail 40 ${env.APP}
                exit 1
              fi
              echo 'Container is running'
            """
          }
        }
      }
    }
    stage('Firewall') {
      when { expression { params.DEPLOY_TYPE == 'private' } }
      steps {
        catchError(buildResult: 'SUCCESS', stageResult: 'UNSTABLE') {
          script {
            def lines = [
              'iptables -F INPUT',
              'iptables -A INPUT -i lo -j ACCEPT',
              'iptables -A INPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT'
            ]
            for (r in params.FIREWALL_RULES.split(';')) {
              def p = r.trim().split('\\|')
              if (p.size() == 3 && p[0] ==~ /tcp|udp/ && p[1] ==~ /\d{1,5}/ && p[2] ==~ /[0-9.\/]+/) {
                lines << "iptables -A INPUT -p ${p[0]} --dport ${p[1]} -s ${p[2]} -j ACCEPT".toString()
              }
            }
            lines << 'iptables -P INPUT DROP'
            writeFile file: 'firewall.sh', text: lines.join('\n') + '\n'
            archiveArtifacts artifacts: 'firewall.sh'

            if (params.HYPERVISOR == 'virtualbox') {
              withCredentials([file(credentialsId: 'private-vm-ssh-key', variable: 'VM_KEY')]) {
                sh """
                  cp "\$VM_KEY" /tmp/vm_key_${BUILD_NUMBER}
                  chmod 600 /tmp/vm_key_${BUILD_NUMBER}
                  trap 'rm -f /tmp/vm_key_${BUILD_NUMBER}' EXIT
                  ssh -i /tmp/vm_key_${BUILD_NUMBER} -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null ${env.VM_USER}@${env.VM_HOST} \
                    "docker run --rm -i --net container:${env.APP} --cap-add NET_ADMIN alpine sh -c 'apk add --no-cache iptables >/dev/null 2>&1 </dev/null; sh -e'" < firewall.sh
                """
              }
            } else {
              sh """
                docker run --rm --net container:${env.APP} --cap-add NET_ADMIN -e RULES="\$(cat firewall.sh)" alpine sh -c 'apk add --no-cache iptables >/dev/null 2>&1; echo "\$RULES" | sh -e'
              """
            }
          }
        }
      }
    }
    stage('Terraform') {
      when { expression { params.DEPLOY_TYPE == 'public' } }
      steps {
        script {
          def modules = [aws: (params.COMPUTE == 'lambda' ? 'aws-lambda' : 'aws-ec2'), azure: 'azure', gcp: 'gcp', oracle: 'oracle']
          def mod = modules[params.CLOUD]
          if (!mod) {
            error('Choose a cloud for a public deployment')
          }
          echo "Public deployment: terraform/${mod}"

          def rules = []
          for (r in params.FIREWALL_RULES.split(';')) {
            def p = r.trim().split('\\|')
            if (p.size() == 3 && p[0] ==~ /tcp|udp/ && p[1] ==~ /\d{1,5}/ && p[2] ==~ /[0-9.\/]+/) {
              rules << "{\"protocol\":\"${p[0]}\",\"port\":${p[1]},\"source_cidr\":\"${p[2]}\"}".toString()
            }
          }
          writeFile file: "terraform/${mod}/terraform.tfvars.json", text: "{\"firewall_rules\":[${rules.join(',')}]}"

          sh "terraform -chdir=terraform/${mod} init -backend=false -input=false"
          sh "terraform -chdir=terraform/${mod} validate"

          if (params.CLOUD == 'aws') {
            // AWS target: create the resources in LocalStack (an AWS emulator) instead of a real account
            def args = "-input=false -auto-approve -var use_localstack=true -var localstack_endpoint=${env.LOCALSTACK_URL}"
            if (mod == 'aws-ec2') {
              args += " -var ami_id=${env.LOCALSTACK_AMI}"
            }
            sh "terraform -chdir=terraform/${mod} ${params.TF_ACTION} ${args}"
            if (params.TF_ACTION == 'apply') {
              sh "terraform -chdir=terraform/${mod} output"
            }
          } else {
            echo 'Terraform code is valid. A live apply needs real cloud credentials for this provider.'
          }
        }
      }
    }
    stage('Deploy to Azure VM') {
      when { expression { params.DEPLOY_TYPE == 'public' && params.CLOUD == 'azure' } }
      steps {
        script {
          def ssh = "ssh -i ${env.AZURE_KEY} -o StrictHostKeyChecking=no -o BatchMode=yes ${env.AZURE_USER}@${env.AZURE_HOST}"
          sh """
            docker save ${env.APP}:${BUILD_NUMBER} | ${ssh} docker load
            ${ssh} 'docker rm -f ${env.APP} || true'
            ${ssh} 'docker run -d --name ${env.APP} -p ${params.HOST_PORT}:${params.APP_PORT} ${env.APP}:${BUILD_NUMBER}'
            sleep 15
            if ! ${ssh} 'docker ps --filter name=${env.APP} --filter status=running -q' | grep -q .; then
              ${ssh} 'docker logs --tail 40 ${env.APP}'
              exit 1
            fi
          """
          echo "Deployed. Open http://${env.AZURE_HOST}:${params.HOST_PORT}"
        }
      }
    }
  }
}