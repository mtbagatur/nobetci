.PHONY: up setup test burst db-outage bad-release graylog-outage alert-noise elk grafana weblogic weblogic-db-freeze down reports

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
weblogic:      ## add-on: WebLogic Admin Server + data source (needs Oracle registry login, see docs/examples/weblogic-db-freeze)
	docker compose -f compose.yaml -f compose.weblogic.yaml up -d postgres weblogic
weblogic-db-freeze: ## scenario 5: database frozen 120 s under WebLogic
	scripts/weblogic-db-freeze.sh freeze120 120 8
reports:       ## list generated incident reports
	@ls -1 reports
down:          ## stop everything (data is kept)
	docker compose -f compose.yaml -f compose.elk.yaml -f compose.weblogic.yaml -f compose.grafana.yaml stop
