FROM jenkins/jenkins:2.528.2-lts-jdk21
RUN jenkins-plugin-cli --plugins workflow-aggregator configuration-as-code job-dsl
USER root
RUN apt-get update && apt-get install -y --no-install-recommends curl python3 && rm -rf /var/lib/apt/lists/*
USER jenkins
