pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
    }

    parameters {
        string(name: 'HEALTH_PATH', defaultValue: '/health',
               description: 'Set to /broken to practise rollback')
    }

    environment {
        IMAGE_NAME = 'soc2-compliance-lab'
        S3_BUCKET  = 'soc2-bucket-evidence'
        APP_NAME   = 'soc2-app'
        APP_PORT   = '5000'
    }

    stages {
        stage('Checkout') {
            steps {
                sh 'rm -rf evidence'
                checkout scm
                sh '''
                    mkdir -p evidence
                    {
                      echo "commit=$(git rev-parse HEAD)"
                      echo "build=${BUILD_URL}"
                      echo "time=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
                      trivy --version
                    } > evidence/build-info.txt
                '''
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
                sh 'docker build -t ${IMAGE_NAME}:${BUILD_NUMBER} .'
            }
        }

        stage('Trivy Scans (reports)') {
            steps {
                sh '''
                    trivy fs --scanners vuln,misconfig,secret \
                      --skip-dirs .venv --skip-dirs .git --skip-dirs evidence \
                      --format json --output evidence/filesystem-report.json .

                    trivy image --scanners vuln --format json \
                      --output evidence/docker-image-report.json \
                      ${IMAGE_NAME}:${BUILD_NUMBER}
                '''
            }
        }

        stage('Security Gate') {
            steps {
                sh '''
                    rc=0
                    trivy fs --scanners vuln,misconfig,secret \
                      --skip-dirs .venv --skip-dirs .git --skip-dirs evidence \
                      --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 . || rc=1

                    trivy image --scanners vuln \
                      --severity HIGH,CRITICAL --ignore-unfixed --exit-code 1 \
                      ${IMAGE_NAME}:${BUILD_NUMBER} || rc=1

                    echo "gate_exit_code=$rc" >> evidence/build-info.txt
                    exit $rc
                '''
            }
        }

        stage('Approve Deployment') {
            when { expression { env.BRANCH_NAME == 'main' || env.GIT_BRANCH == 'origin/main' } }
            steps {
                timeout(time: 30, unit: 'MINUTES') {
                    script {
                        def who = input(message: 'Deploy this build?', ok: 'Deploy',
                                        submitterParameter: 'APPROVER')
                        sh "echo 'approved_by=${who}' >> evidence/build-info.txt"
                    }
                }
            }
        }

        stage('Deploy with Rollback') {
            when { expression { env.BRANCH_NAME == 'main' || env.GIT_BRANCH == 'origin/main' } }
            steps {
                sh '''
                    OLD=$(docker inspect -f '{{.Image}}' ${APP_NAME} 2>/dev/null || true)

                    start() {
                        docker rm -f ${APP_NAME} >/dev/null 2>&1 || true
                        docker run -d --name ${APP_NAME} --restart unless-stopped \
                          -p 127.0.0.1:${APP_PORT}:${APP_PORT} "$1"
                    }

                    start ${IMAGE_NAME}:${BUILD_NUMBER}

                    for i in 1 2 3 4 5 6; do
                        sleep 5
                        if curl -fsS http://127.0.0.1:${APP_PORT}${HEALTH_PATH}; then
                            echo "deploy=success" >> evidence/build-info.txt
                            exit 0
                        fi
                    done

                    echo "Health check failed"
                    docker logs --tail 30 ${APP_NAME} || true
                    if [ -n "$OLD" ]; then
                        start "$OLD"
                        echo "deploy=failed_rolled_back" >> evidence/build-info.txt
                    else
                        docker rm -f ${APP_NAME}
                        echo "deploy=failed_no_previous_version" >> evidence/build-info.txt
                    fi
                    exit 1
                '''
            }
        }
    }

    post {
        always {
            archiveArtifacts artifacts: 'evidence/*', allowEmptyArchive: true, fingerprint: true
            sh '''
                if [ -d evidence ]; then
                    aws s3 cp evidence/ \
                      s3://${S3_BUCKET}/${JOB_BASE_NAME}/build-${BUILD_NUMBER}/ \
                      --recursive --only-show-errors
                fi
            '''
        }
        success { echo 'Pipeline completed successfully.' }
        failure { echo 'Pipeline failed. Review the console output.' }
    }
}

