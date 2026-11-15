
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        skipDefaultCheckout()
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
        withCredentials([
            string(
                credentialsId: 'aws-access-key-id',
                variable: 'AWS_ACCESS_KEY_ID'
            ),
            string(
                credentialsId: 'aws-secret-access-key',
                variable: 'AWS_SECRET_ACCESS_KEY'
            )
        ]) {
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
