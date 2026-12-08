.PHONY: up setup test burst db-outage bad-release graylog-outage elk down reports

up:            ## start the whole stack
	docker compose up -d --build
setup:         ## create the Graylog input, notification and alert definitions (idempotent)
	docker compose run --rm graylog-setup
test:          ## unit tests of the triage service
	cd triage && python3 -m unittest -q
burst:         ## scenario 1: burst of failed logins
	scripts/login-burst.sh 30
db-outage:     ## scenario 2: database frozen for 75 seconds
	scripts/db-outage.sh 75
bad-release:   ## scenario 3: a release that cannot become ready, rolled back automatically
	scripts/deploy.sh 1
graylog-outage: ## scenario 4: Graylog down for 5 min, logs wait in Kafka
	scripts/graylog-outage.sh outage300 300 30
elk:           ## add-on: ELK reads the same Kafka topic (stop graylog/opensearch/mongodb first on small machines)
	docker compose -f compose.yaml -f compose.elk.yaml up -d elasticsearch logstash kibana
reports:       ## list generated incident reports
	@ls -1 reports
down:          ## stop everything (data is kept)
	docker compose -f compose.yaml -f compose.elk.yaml stop
