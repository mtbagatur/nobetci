// Release gate: the deploy stage runs only if nothing is paging and real logins work.
pipelineJob('release-gate') {
  definition {
    cps {
      sandbox(true)
      script('''
pipeline {
  agent any
  options { timeout(time: 5, unit: 'MINUTES') }
  stages {
    stage('No page firing') {
      steps {
        sh """
          curl -s http://prometheus:9090/api/v1/query --data-urlencode 'query=ALERTS{alertstate="firing",severity="page"}' > alerts.json
          python3 -c 'import json; r=json.load(open("alerts.json"))["data"]["result"]; [print("firing:", a["metric"]["alertname"]) for a in r]; raise SystemExit(1 if r else 0)'
        """
      }
    }
    stage('Smoke logins') {
      steps { sh 'KC_URL=http://keycloak:8080 bash /repo/scripts/smoke.sh' }
    }
    stage('Deploy') {
      steps { echo 'gate open: deploy would run here' }
    }
  }
}
''')
    }
  }
}
