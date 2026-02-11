pipeline {
    agent any
    
    environment {
        IMAGE_NAME = 'flask-app'
        IMAGE_TAG = "${BUILD_NUMBER}"
        BUILD_DATE = sh(script: "date +%Y%m%d-%H%M%S", returnStdout: true).trim()
        KUBECONFIG = '/var/jenkins_home/.kube/config'
        APP_DIR = '/var/jenkins_home/workspace/kubernetes-cicd-demo'
    }
    
    stages {
        stage('Cleanup Old Images') {
            steps {
                echo 'Removing all old flask-app images to force fresh build...'
                sh '''
                    docker images ${IMAGE_NAME} -q | xargs -r docker rmi -f || true
                    echo "Remaining images:"
                    docker images ${IMAGE_NAME} || echo "No flask-app images found - good!"
                '''
            }
        }
        
        stage('Fix Docker Permissions') {
            steps {
                echo 'Ensuring Docker socket permissions...'
                sh '''
                    ls -la /var/run/docker.sock || true
                    docker ps > /dev/null 2>&1 || echo "Warning: Docker permission issue detected"
                '''
            }
        }
        
        stage('Verify Workspace') {
            steps {
                echo 'Verifying workspace files...'
                sh '''
                    echo "=== Workspace contents ==="
                    ls -la ${APP_DIR}
                    echo ""
                    echo "=== App.py content (first 20 lines) ==="
                    head -20 ${APP_DIR}/app.py
                    echo ""
                    echo "=== Checking for version string ==="
                    grep -i "version" ${APP_DIR}/app.py || echo "No version string found"
                '''
            }
        }
        
        stage('Build Docker Image') {
            steps {
                script {
                    echo "Building Docker image: ${IMAGE_NAME}:${IMAGE_TAG} with NO CACHE"
                    sh """
                        cd ${APP_DIR}
                        echo "=== Starting build at \$(date) ==="
                        docker build --no-cache --pull \
                            --build-arg BUILD_DATE=${BUILD_DATE} \
                            -t ${IMAGE_NAME}:${IMAGE_TAG} \
                            . 2>&1 | tee /tmp/build-${BUILD_NUMBER}.log
                        docker tag ${IMAGE_NAME}:${IMAGE_TAG} ${IMAGE_NAME}:latest
                        echo ""
                        echo "=== Build completed at \$(date) ==="
                        echo ""
                        echo "=== Images created ==="
                        docker images ${IMAGE_NAME} --format "table {{.Repository}}\\t{{.Tag}}\\t{{.CreatedAt}}"
                    """
                }
            }
        }
        
        stage('Verify Image Built') {
            steps {
                echo 'Verifying image was actually created...'
                sh """
                    if docker images ${IMAGE_NAME}:${IMAGE_TAG} | grep -q ${IMAGE_TAG}; then
                        echo "✅ Image ${IMAGE_NAME}:${IMAGE_TAG} found!"
                    else
                        echo "❌ ERROR: Image ${IMAGE_NAME}:${IMAGE_TAG} NOT found!"
                        exit 1
                    fi
                    echo ""
                    echo "Image details:"
                    docker inspect ${IMAGE_NAME}:${IMAGE_TAG} --format='Created: {{.Created}}' || true
                """
            }
        }
        
        stage('Test New Image') {
            steps {
                echo 'Testing newly built image...'
                sh """
                    docker run -d --name test-build-${BUILD_NUMBER} -p 5010:5000 ${IMAGE_NAME}:${IMAGE_TAG}
                    sleep 5
                    echo "=== Testing application response ==="
                    docker exec test-build-${BUILD_NUMBER} python -c "
import urllib.request
import sys
try:
    response = urllib.request.urlopen('http://localhost:5000')
    content = response.read().decode()
    print('Response from app:')
    print(content)
    print('')
    try:
        version_response = urllib.request.urlopen('http://localhost:5000/version')
        version_content = version_response.read().decode()
        print('Version endpoint:')
        print(version_content)
    except:
        print('Version endpoint not available')
except Exception as e:
    print(f'Error testing app: {e}')
    sys.exit(1)
"
                    echo ""
                    echo "Cleaning up test container..."
                    docker stop test-build-${BUILD_NUMBER}
                    docker rm test-build-${BUILD_NUMBER}
                """
            }
        }
        
        stage('Deploy to Kubernetes') {
            steps {
                script {
                    echo "Deploying ${IMAGE_NAME}:${IMAGE_TAG} to Kubernetes"
                    sh """
                        kubectl apply -f ${APP_DIR}/k8s-deployment.yaml
                        kubectl set image deployment/flask-app \
                            flask-app=${IMAGE_NAME}:${IMAGE_TAG} \
                            --record=true
                        echo ""
                        echo "Waiting for rollout to complete..."
                        kubectl rollout status deployment/flask-app --timeout=3m
                        echo ""
                        echo "=== Deployment Status ==="
                        kubectl get deployments flask-app
                        echo ""
                        echo "=== Pods Status ==="
                        kubectl get pods -l app=flask-app -o wide
                        echo ""
                        echo "=== Pod Images ==="
                        kubectl get pods -l app=flask-app -o jsonpath='{range .items[*]}{.metadata.name}{"\\t"}{.spec.containers[0].image}{"\\n"}{end}'
                    """
                }
            }
        }
        
        stage('Verify Deployment') {
            steps {
                script {
                    echo 'Verifying deployment in Kubernetes...'
                    sh """
                        echo "=== Rollout History ==="
                        kubectl rollout history deployment/flask-app | tail -5
                        echo ""
                        echo "=== Testing Pod Response ==="
                        POD_NAME=\$(kubectl get pods -l app=flask-app -o jsonpath='{.items[0].metadata.name}')
                        echo "Testing pod: \$POD_NAME"
                        kubectl exec \$POD_NAME -- python -c "
import urllib.request
try:
    response = urllib.request.urlopen('http://localhost:5000')
    print('Pod response:', response.read().decode())
except Exception as e:
    print('Error:', e)
"
                        echo ""
                        echo "=== Service Details ==="
                        kubectl get svc flask-app-service
                    """
                }
            }
        }
    }
    
    post {
        success {
            echo '========================================='
            echo '✅ Pipeline completed successfully!'
            echo "   Version: ${IMAGE_NAME}:${IMAGE_TAG}"
            echo "   Build Date: ${BUILD_DATE}"
            echo ''
            echo 'Access your app:'
            echo '   kubectl port-forward svc/flask-app-service 8081:5000'
            echo '   curl http://localhost:8081'
            echo '========================================='
        }
        failure {
            echo '========================================='
            echo '❌ Pipeline failed!'
            echo 'Check the console output above for errors.'
            echo '========================================='
        }
        always {
            echo 'Cleaning up old images (keeping last 3 builds)...'
            sh """
                docker images ${IMAGE_NAME} --format '{{.Tag}}' | \
                    grep -v latest | \
                    sort -rn | \
                    tail -n +4 | \
                    xargs -r -I {} docker rmi ${IMAGE_NAME}:{} 2>/dev/null || true
            """
        }
    }
}
