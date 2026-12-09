.PHONY: up setup test burst db-outage bad-release graylog-outage alert-noise elk grafana mq mq-consumer-stop jenkins n8n weblogic weblogic-db-freeze k8s-probes down reports

up:            ## start the whole stack
	docker compose up -d --build
setup:         ## create the Graylog input, notification and alert definitions (idempotent)
	docker compose run --rm graylog-setup
test:          ## triage evidence and alert-definition migration tests
	cd triage && python3 -m unittest -q
	python3 -m unittest discover -s graylog -q
burst:         ## scenario 1: burst of failed logins
	scripts/login-burst.sh 30
db-outage:     ## scenario 2: database frozen for 75 seconds
	scripts/db-outage.sh 75
bad-release:   ## scenario 3: a release that cannot become ready, rolled back automatically
	scripts/deploy.sh 1
graylog-outage: ## scenario 4: Graylog down for 5 min, logs wait in Kafka
	scripts/graylog-outage.sh outage300 300 30
alert-noise:   ## two incidents: compare Graylog events with triage reports (about 15 min)
	scripts/alert-noise.sh $${LABEL:-noise-$$(date -u +%Y%m%dT%H%M%SZ)}
elk:           ## add-on: ELK reads the same Kafka topic (stop graylog/opensearch/mongodb first on small machines)
	docker compose -f compose.yaml -f compose.elk.yaml up -d elasticsearch logstash kibana
grafana:       ## add-on: provisioned login-health dashboard on localhost:3000
	python3 grafana/make_dashboard.py
	docker compose -f compose.yaml -f compose.grafana.yaml up -d postgres keycloak prometheus grafana
mq:            ## add-on: IBM MQ developer queue manager + queue-depth exporter (LICENSE=accept: IBM MQ Advanced for Developers licence)
	mkdir -p mq/secrets && for f in app admin; do [ -s mq/secrets/$$f ] || python3 -c 'import secrets;print(secrets.token_urlsafe(18),end="")' > mq/secrets/$$f; done
	docker compose -f compose.yaml -f compose.mq.yaml up -d mq mq-exporter prometheus
mq-consumer-stop: ## scenario 6: MQ consumer stops for 10 min while the producer sends 10 msg/s (about 16 min)
	python3 scripts/mq-consumer-stop.py stop600 900 120 600 10
jenkins:       ## add-on: Jenkins with a release-gate pipeline (no page firing + smoke logins) on localhost:8081
	mkdir -p jenkins/secrets && [ -s jenkins/secrets/admin ] || python3 -c 'import secrets;print(secrets.token_urlsafe(18),end="")' > jenkins/secrets/admin
	docker compose -f compose.yaml -f compose.jenkins.yaml up -d --build postgres keycloak prometheus jenkins
n8n:           ## add-on: n8n alert-intake webhook (dedup per alert and service, 10 min) on 127.0.0.1:5689
	docker compose -f compose.yaml -f compose.n8n.yaml run --rm --entrypoint sh n8n-lab -c 'n8n import:workflow --input=/import/alert-intake.json && n8n update:workflow --id=nobetciAlertIntake --active=true'
	docker compose -f compose.yaml -f compose.n8n.yaml up -d n8n-lab
weblogic:      ## add-on: WebLogic Admin Server + data source (needs Oracle registry login, see docs/examples/weblogic-db-freeze)
	docker compose -f compose.yaml -f compose.weblogic.yaml up -d postgres weblogic
weblogic-db-freeze: ## scenario 5: database frozen 120 s under WebLogic
	scripts/weblogic-db-freeze.sh freeze120 120 8
k8s-probes:    ## scenario 7: kind cluster, PostgreSQL frozen 120 s, liveness on /health/live (A) vs /health/ready (B); deletes the cluster after
	scripts/k8s-probes.sh A; scripts/k8s-probes.sh B; kind delete cluster --name nobetci
reports:       ## list generated incident reports
	@ls -1 reports
down:          ## stop everything (data is kept)
	docker compose -f compose.yaml -f compose.elk.yaml -f compose.weblogic.yaml -f compose.grafana.yaml -f compose.mq.yaml -f compose.jenkins.yaml -f compose.n8n.yaml stop
