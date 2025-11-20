terraform {
     required_providers {
       aws = {
         source  = "hashicorp/aws"
         version = "~> 6.0"
       }
     }
   }

   provider "aws" {
     region = "us-east-1"
   }

   resource "aws_ecs_cluster" "main" {
    name = "my-ecs-cluster"
   }

   resource "aws_vpc" "main" {
     cidr_block           = "10.0.0.0/16"
     enable_dns_hostnames = true
     enable_dns_support   = true

     tags = {
       Name = "ecs-vpc"
     }
   }

   resource "aws_subnet" "public_1" {
     vpc_id                  = aws_vpc.main.id
     cidr_block              = "10.0.1.0/24"
     availability_zone       = "us-east-1a"
     map_public_ip_on_launch = true
   
     tags = {
       Name = "ecs-public-subnet-1"
     }
   }
   

   resource "aws_internet_gateway" "main" {
    vpc_id = aws_vpc.main.id
  
    tags = {
      Name = "ecs-igw"
    }
   }
   

  resource "aws_route_table" "public" {
    vpc_id = aws_vpc.main.id

    route {
      cidr_block = "0.0.0.0/0"
      gateway_id = aws_internet_gateway.main.id
    }

    tags = {
      Name = "ecs-public-rt"
    }
  }

  resource "aws_route_table_association" "public_1" {
    subnet_id      = aws_subnet.public_1.id
    route_table_id = aws_route_table.public.id
  }
  

  resource "aws_security_group" "ecs_tasks" {
    name        = "ecs-tasks-sg"
    description = "Security group for ECS tasks"
    vpc_id      = aws_vpc.main.id
  
    ingress {
      from_port       = 8000
      to_port         = 8000
      protocol        = "tcp"
      cidr_blocks = ["0.0.0.0/0"]

    }
  
    egress {
      from_port   = 0
      to_port     = 0
      protocol    = "-1"
      cidr_blocks = ["0.0.0.0/0"]
    }
  
    tags = {
      Name = "ecs-tasks-sg"
    }
  }

  data "aws_iam_role" "ecs_task_execution_role" {
    name = "LabRole"
  }


  resource "aws_ecs_task_definition" "app" {
    family                   = "class-api"
    network_mode             = "awsvpc"
    cpu                      = "256"
    memory                   = "512"
    requires_compatibilities = ["FARGATE"]

    execution_role_arn = data.aws_iam_role.ecs_task_execution_role.arn
    task_role_arn      = data.aws_iam_role.ecs_task_execution_role.arn

    container_definitions = jsonencode([
      {
        name      = "class-api"
        image     = "bubbaj/class-api-it4200-2025-fall:20.9.0"
        essential = true
        portMappings = [
          {
            containerPort = 8000
            hostPort      = 8000
            protocol      = "tcp"
          }
        ]
      }
    ])
  }


  resource "aws_ecs_service" "app_service" {
    name            = "class-api-service"
    cluster         = aws_ecs_cluster.main.id
    task_definition = aws_ecs_task_definition.app.arn
    desired_count   = 1
    launch_type     = "FARGATE"

    network_configuration {
      subnets         = [aws_subnet.public_1.id]
      security_groups = [aws_security_group.ecs_tasks.id]
      assign_public_ip = true
    }
    depends_on = [
      aws_route_table_association.public_1,
      aws_ecs_task_definition.app
    ]
  }


  