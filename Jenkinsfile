```groovy
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    environment {
        IMAGE_NAME = 'soc2-compliance-lab'
        S3_BUCKET = 'soc2-bucket-evidence'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Python Unit Tests') {
            steps {
                sh '''
                    python3 -m venv .venv
                    .venv/bin/pip install -r requirements.txt
                    .venv/bin/python -m pytest -v
                '''
            }
        }

        stage('Build Docker Image') {
            steps {
                sh '''
                    docker build \
                      -t ${IMAGE_NAME}:${BUILD_NUMBER} \
                      -t ${IMAGE_NAME}:latest .
                '''
            }
        }

        stage('Trivy Filesystem Scan') {
            steps {
                sh '''
                    mkdir -p evidence

                    trivy fs \
                      --scanners vuln,misconfig,secret \
                      --skip-dirs .venv \
                      --skip-dirs .git \
                      --format json \
                      --output evidence/filesystem-report.json \
                      .
                '''
            }
        }

        stage('Trivy Docker Image Scan') {
            steps {
                sh '''
                    trivy image \
                      --scanners vuln \
                      --format json \
                      --output evidence/docker-image-report.json \
                      ${IMAGE_NAME}:${BUILD_NUMBER}
                '''
            }
        }

        stage('Security Evidence Summary') {
            steps {
                sh '''
                    echo "Security evidence generated:"
                    ls -lh evidence/

                    echo "Docker image:"
                    docker images ${IMAGE_NAME}
                '''
            }
        }

        stage('Upload Security Evidence to S3') {
            steps {
                sh '''
                    aws s3 cp evidence/ \
                      s3://${S3_BUCKET}/build-${BUILD_NUMBER}/ \
                      --recursive \
                      --only-show-errors

                    echo "Security evidence uploaded successfully."
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'evidence/*.json',
                             allowEmptyArchive: true,
                             fingerprint: true
        }

        success {
            echo 'SOC 2-inspired DevSecOps pipeline completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Please review the Jenkins console output.'
        }
    }
}
```
