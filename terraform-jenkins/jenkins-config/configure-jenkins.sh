#!/bin/bash
set -euo pipefail

CONFIG_DIR="$(cd "$(dirname "$0")" && pwd)"
JENKINS_HOME=/var/lib/jenkins

# Stop Jenkins before configuration
systemctl stop jenkins

# Install the Jenkins plugin manager
curl -fsSL \
    https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/2.13.2/jenkins-plugin-manager-2.13.2.jar \
    -o /opt/jenkins-plugin-manager.jar

# Install declared plugins
java -jar /opt/jenkins-plugin-manager.jar \
    --war /usr/share/java/jenkins.war \
    --plugin-file "$CONFIG_DIR/plugins.txt" \
    --plugin-download-directory "$JENKINS_HOME/plugins"

# Install JCasC configuration
install -d -m 750 -o jenkins -g jenkins /etc/jenkins

install -m 640 -o jenkins -g jenkins \
    "$CONFIG_DIR/jenkins.yaml" /etc/jenkins/jenkins.yaml

# Create script for retrieving secrets at startup
cat > /usr/local/bin/jenkins-load-secrets <<'EOF'
#!/bin/bash
set -euo pipefail
umask 077

install -d -m 700 /run/jenkins-secrets

aws secretsmanager get-secret-value \
    --region eu-west-1 \
    --secret-id aws-eks-platform/jenkins \
    --query SecretString \
    --output text |
python3 -c '
import json
import sys
from pathlib import Path

secrets = json.load(sys.stdin)

for key in ("JENKINS_ADMIN_PASSWORD", "GITHUB_PAT"):
    Path("/run/jenkins-secrets", key).write_text(secrets[key])
'

chown -R jenkins:jenkins /run/jenkins-secrets
EOF

chmod 750 /usr/local/bin/jenkins-load-secrets

# Configure Jenkins systemd service
mkdir -p /etc/systemd/system/jenkins.service.d

cat > /etc/systemd/system/jenkins.service.d/configuration.conf <<'EOF'
[Service]
Environment="JAVA_OPTS=-Djava.awt.headless=true -Djenkins.install.runSetupWizard=false"
Environment="CASC_JENKINS_CONFIG=/etc/jenkins/jenkins.yaml"
Environment="SECRETS=/run/jenkins-secrets"
ExecStartPre=+/usr/local/bin/jenkins-load-secrets
EOF

# Correct ownership and start Jenkins
chown -R jenkins:jenkins "$JENKINS_HOME/plugins"

systemctl daemon-reload
systemctl enable jenkins
systemctl restart jenkins