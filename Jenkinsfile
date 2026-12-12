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
    string(name: 'FIREWALL_RULES', defaultValue: 'tcp|8081|0.0.0.0/0', description: 'proto|port|cidr separated by ;')
  }
  environment {
    APP = "app-${params.HOST_PORT}"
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
        dir('app') {   // the user's application goes into its own folder
          git url: (params.REPO_URL?.trim() ?: 'https://github.com/Akash527-alt/sample-app.git'), branch: 'main'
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
            sh """
              docker run --rm --net container:${env.APP} --cap-add NET_ADMIN -e RULES="\$(cat firewall.sh)" alpine sh -c 'apk add --no-cache iptables >/dev/null 2>&1; echo "\$RULES" | sh -e'
            """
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

          // turn the UI's firewall rules into Terraform input (values are validated first)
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
          echo 'Terraform code is valid. Run plan/apply with cloud credentials to create the resources.'
        }
      }
    }
  }
}
