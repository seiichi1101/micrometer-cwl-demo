AWS_REGION    := eu-central-1
AWS_ACCOUNT_ID := $(shell aws sts get-caller-identity --query Account --output text)
PROJECT_NAME  := micrometer-cwl-demo
ENVIRONMENT   := dev
ECR_REPO      := $(AWS_ACCOUNT_ID).dkr.ecr.$(AWS_REGION).amazonaws.com/$(PROJECT_NAME)
IMAGE_TAG     := latest
ECS_CLUSTER   := $(PROJECT_NAME)-$(ENVIRONMENT)
ECS_SERVICE   := $(PROJECT_NAME)-$(ENVIRONMENT)

.PHONY: build push deploy all

# Build, push, and deploy in one step
all: build push deploy

# Build Docker image for linux/amd64 (ECS Fargate)
build:
	docker build --platform linux/amd64 -t $(ECR_REPO):$(IMAGE_TAG) .

# Authenticate to ECR and push image
push:
	aws ecr get-login-password --region $(AWS_REGION) | \
		docker login --username AWS --password-stdin $(AWS_ACCOUNT_ID).dkr.ecr.$(AWS_REGION).amazonaws.com
	docker push $(ECR_REPO):$(IMAGE_TAG)

# Force new ECS deployment with the latest task definition revision
deploy:
	aws ecs update-service \
		--region $(AWS_REGION) \
		--cluster $(ECS_CLUSTER) \
		--service $(ECS_SERVICE) \
		--task-definition $(PROJECT_NAME)-$(ENVIRONMENT) \
		--force-new-deployment \
		--query 'service.{status:status,desiredCount:desiredCount}' \
		--output table

