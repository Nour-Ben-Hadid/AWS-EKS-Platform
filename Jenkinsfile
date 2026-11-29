
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        skipDefaultCheckout()
    }
    triggers {
        pollSCM('H/2 * * * *')
    }

    environment {
        IMAGE_NAME = 'aws-eks-platform-app'
        COMPOSE_PROJECT_NAME = "eks-ci-${BUILD_NUMBER}"
        AWS_DEFAULT_REGION = 'eu-west-1'
        ECR_REPOSITORY = '<ECR_REPOSITORY_URI>'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm

                script {
                    env.IMAGE_TAG = sh(
                        script: 'git rev-parse --short=12 HEAD',
                        returnStdout: true
                    ).trim()
                }
            }
        }

        stage('Backend Tests') {
            steps {
                sh '''
                    docker compose -f application/compose.ci.yml up \
                        --build \
                        --abort-on-container-exit \
                        --exit-code-from backend-tests
                '''
            }
        }

        stage('Docker Build') {
            steps {
                sh '''
                    docker build \
                        -t "$IMAGE_NAME:$IMAGE_TAG" \
                        -f application/backend/Dockerfile \
                        application/
                '''
            }
        }

        stage('Trivy Security Scan') {
            steps {
                sh '''
                    trivy image \
                        --severity HIGH,CRITICAL \
                        --ignore-unfixed \
                        --exit-code 1 \
                        "$IMAGE_NAME:$IMAGE_TAG"
                '''
            }
        }

        stage('ECR Push') {
            steps {
                sh '''
                    set +x
                    set -eu

                    export DOCKER_CONFIG=$(mktemp -d)
                    trap 'rm -rf "$DOCKER_CONFIG"' EXIT

                    aws ecr get-login-password \
                        --region "$AWS_DEFAULT_REGION" > "$DOCKER_CONFIG/ecr-token"

                    docker login \
                        --username AWS \
                        --password-stdin "${ECR_REPOSITORY%%/*}" \
                        < "$DOCKER_CONFIG/ecr-token"

                    rm -f "$DOCKER_CONFIG/ecr-token"

                    docker tag "$IMAGE_NAME:$IMAGE_TAG" \
                        "$ECR_REPOSITORY:$IMAGE_TAG-$BUILD_NUMBER"

                    docker push \
                        "$ECR_REPOSITORY:$IMAGE_TAG-$BUILD_NUMBER"
                '''
            }
        }


        stage('Update GitOps Image Tag') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'github-credentials',
                        usernameVariable: 'GIT_USERNAME',
                        passwordVariable: 'GIT_TOKEN'
                    )
                ]) {
                    sh '''
                        set +x
                        set -eu

                        NEW_TAG="$IMAGE_TAG-$BUILD_NUMBER"

                        python3 - "$NEW_TAG" <<'PY'
import pathlib
import re
import sys

path = pathlib.Path("helm/aws-eks-app/values.yaml")
content = path.read_text()
new_tag = sys.argv[1]

pattern = r'(?m)^(image:[ \\t]*\\n(?:[ \\t]+[^\\n]*\\n)*?[ \\t]+tag:[ \\t]*)[^\\n]+'
updated, count = re.subn(
    pattern,
    lambda match: match.group(1) + '"' + new_tag + '"',
    content,
    count=1
)

if count != 1:
    raise SystemExit("Could not find image.tag in values.yaml")

path.write_text(updated)
PY

                        git config user.name "Jenkins CI"
                        git config user.email "jenkins-ci@users.noreply.github.com"

                        git add helm/aws-eks-app/values.yaml
                        git commit -m "chore(gitops): deploy image $NEW_TAG"

                        ASKPASS=$(mktemp)
                        trap 'rm -f "$ASKPASS"' EXIT

                        cat > "$ASKPASS" <<'EOF'
#!/bin/sh
case "$1" in
    *Username*) printf '%s\\n' "$GIT_USERNAME" ;;
    *Password*) printf '%s\\n' "$GIT_TOKEN" ;;
esac
EOF
                        chmod 700 "$ASKPASS"

                        export GIT_ASKPASS="$ASKPASS"
                        export GIT_TERMINAL_PROMPT=0

                        git -c credential.helper= \
                            push origin HEAD:main
                    '''
                }
            }
        }

    }

    post {
        always {
            sh '''
                docker compose -f application/compose.ci.yml down -v
            '''
        }

        success {
            echo 'CI pipeline completed successfully.'
        }

        failure {
            echo 'CI pipeline failed.'
        }
    }
}
