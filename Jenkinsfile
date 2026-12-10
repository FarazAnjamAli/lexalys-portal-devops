// ---------------------------------------------------------------------------
// Assignment 3 - Jenkins pipeline: build, deploy and Selenium test stage
// Plugins: Git, Pipeline, Docker Pipeline, GitHub (webhook trigger),
//          JUnit (test report), Email Extension (result email)
//
// Flow: GitHub push -> webhook -> this pipeline
//   1. Commit info  - who pushed (author email is read from the commit)
//   2. Build        - npm install + syntax check inside node:22-alpine
//   3. Deploy       - docker compose -f docker-compose.ci.yml up -d
//   4. Smoke test   - wait until http://localhost:8082/health is ok
//   5. Fetch tests  - clone the Selenium test repository from GitHub
//   6. Selenium     - run the tests in the markhobson/maven-chrome container
//                     (headless Chrome + ChromeDriver + Maven + JDK)
//   7. Email the test results to the person who made the push
// ---------------------------------------------------------------------------
pipeline {
    agent any

    triggers {
        githubPush()          // fired by the GitHub webhook
    }

    options {
        disableConcurrentBuilds()
        timeout(time: 25, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    environment {
        COMPOSE_FILE         = 'docker-compose.ci.yml'
        COMPOSE_PROJECT_NAME = 'lexalys-ci'
        APP_PORT             = '8082'
        TEST_REPO            = 'https://github.com/FarazAnjamAli/lexalys-portal-selenium-tests.git'
        TEST_IMAGE           = 'markhobson/maven-chrome:jdk-21'
    }

    stages {
        stage('Commit info') {
            steps {
                script {
                    // The recipient is taken from the commit itself - nothing is hard-coded
                    env.COMMIT_EMAIL  = sh(script: "git log -1 --pretty=format:'%ae'", returnStdout: true).trim()
                    env.COMMIT_AUTHOR = sh(script: "git log -1 --pretty=format:'%an'", returnStdout: true).trim()
                    env.COMMIT_MSG    = sh(script: "git log -1 --pretty=format:'%s'",  returnStdout: true).trim()
                    env.COMMIT_SHA    = sh(script: "git rev-parse --short HEAD",       returnStdout: true).trim()
                    env.JENKINS_UID   = sh(script: 'id -u', returnStdout: true).trim()
                    env.JENKINS_GID   = sh(script: 'id -g', returnStdout: true).trim()
                    env.PUBLIC_IP     = sh(script: "curl -s --max-time 3 https://checkip.amazonaws.com || hostname -I | awk '{print \$1}'", returnStdout: true).trim()
                }
                echo "Commit ${env.COMMIT_SHA} by ${env.COMMIT_AUTHOR} <${env.COMMIT_EMAIL}>: ${env.COMMIT_MSG}"
            }
        }

        stage('Build (Node.js in Docker)') {
            steps {
                script {
                    docker.image('node:22-alpine').inside('-e HOME=/tmp -e npm_config_cache=/tmp/.npm') {
                        sh 'node -v && npm -v'
                        sh 'npm ci --omit=dev --no-audit --no-fund'
                        sh 'for f in $(find src -name "*.js"); do node --check "$f"; done'
                    }
                }
            }
        }

        stage('Deploy (Docker Compose)') {
            steps {
                sh 'docker compose pull ci-db ci-web'
                sh 'docker compose up -d --force-recreate --remove-orphans'
                sh 'docker compose ps'
            }
        }

        stage('Smoke test') {
            steps {
                sh '''
                    for i in $(seq 1 36); do
                        if curl -fsS "http://localhost:${APP_PORT}/health"; then
                            echo ""; echo "Application is up."; exit 0
                        fi
                        sleep 5
                    done
                    echo "Application did not become healthy in 3 minutes"
                    docker compose logs --tail 80
                    exit 1
                '''
            }
        }

        stage('Fetch Selenium tests') {
            steps {
                dir('selenium-tests') {
                    git url: env.TEST_REPO, branch: 'main'
                }
            }
        }

        stage('Selenium tests (headless Chrome in Docker)') {
            steps {
                dir('selenium-tests') {
                    script {
                        // --network host: the test container reaches the app on localhost:8082
                        // Only this folder is mounted into the container, so the Maven cache lives here too
                        docker.image(env.TEST_IMAGE).inside('--network host --shm-size=1g -e HOME=/tmp') {
                            sh "APP_URL=http://localhost:${APP_PORT} mvn -B -Dmaven.repo.local=.m2repo test"
                        }
                    }
                }
            }
            post {
                always {
                    script {
                        def r = junit(allowEmptyResults: true, testResults: 'selenium-tests/target/surefire-reports/*.xml')
                        env.TESTS_TOTAL  = "${r.totalCount}"
                        env.TESTS_PASSED = "${r.passCount}"
                        env.TESTS_FAILED = "${r.failCount}"
                        env.TESTS_SKIPPED = "${r.skipCount}"
                    }
                }
            }
        }
    }

    post {
        always {
            script {
                def status = currentBuild.currentResult
                def color  = status == 'SUCCESS' ? '#1a7f37' : (status == 'UNSTABLE' ? '#9a6700' : '#cf222e')
                def tests  = env.TESTS_TOTAL ? "${env.TESTS_PASSED} passed, ${env.TESTS_FAILED} failed, ${env.TESTS_SKIPPED} skipped (of ${env.TESTS_TOTAL})" : 'Tests did not run'
                emailext(
                    to: env.COMMIT_EMAIL,
                    subject: "[Jenkins] ${env.JOB_NAME} #${env.BUILD_NUMBER}: ${status} - ${tests}",
                    mimeType: 'text/html',
                    attachmentsPattern: 'selenium-tests/target/surefire-reports/*.txt',
                    body: """
                        <h2 style="color:${color}">Pipeline ${status}</h2>
                        <h3>Selenium test results: ${tests}</h3>
                        <table cellpadding="4">
                          <tr><td><b>Job</b></td><td>${env.JOB_NAME} #${env.BUILD_NUMBER}</td></tr>
                          <tr><td><b>Commit</b></td><td>${env.COMMIT_SHA}: ${env.COMMIT_MSG}</td></tr>
                          <tr><td><b>Pushed by</b></td><td>${env.COMMIT_AUTHOR} &lt;${env.COMMIT_EMAIL}&gt;</td></tr>
                          <tr><td><b>Application</b></td><td><a href="http://${env.PUBLIC_IP}:${env.APP_PORT}">http://${env.PUBLIC_IP}:${env.APP_PORT}</a></td></tr>
                          <tr><td><b>Test report</b></td><td><a href="${env.BUILD_URL}testReport/">${env.BUILD_URL}testReport/</a></td></tr>
                          <tr><td><b>Console log</b></td><td><a href="${env.BUILD_URL}console">${env.BUILD_URL}console</a></td></tr>
                        </table>
                        <p>The per-test Surefire summary is attached.</p>
                    """
                )
            }
        }
    }
}
