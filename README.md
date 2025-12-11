AWS Cloud Infrastructure Project — Gabriel Weinstein Qualls

This repository contains the complete cloud infrastructure that I, Gabriel Weinstein Qualls, designed and deployed for a fictional client, Nosey Analytics, as part of a simulated professional cloud engineering engagement. The goal of the project was to build a scalable, fault-tolerant, production-style AWS environment using Terraform. The environment needed to support a web application that could automatically scale under load, provide detailed observability, and follow best-practice network segmentation.

The final architecture includes a custom VPC, public subnets, internet access, an Application Load Balancer, a fully configured Auto Scaling Group with EC2 instances, CloudWatch monitoring, scaling policies, and a professional-grade blueprint diagram documenting the full system.

Project Summary

Nosey Analytics requested a cloud environment capable of running a lightweight but scalable compute layer for their internal application. The environment needed to be:

Highly Available across multiple Availability Zones

Scalable based on CPU utilization

Observable through AWS-native monitoring

Secure with proper segmentation and security groups

Fully automated using Terraform IaC

Easy to deploy and easy to destroy to minimize recurring costs

This project successfully meets all of those requirements while staying aligned with AWS best practices for small-to-medium production workloads.
Technical Overview of the Infrastructure

1. VPC and Subnetting

A custom VPC (nosey-vpc) was created with two public subnets located in separate Availability Zones. These subnets host the ALB and the EC2 instances with internet access via an Internet Gateway. A route table with a 0.0.0.0/0 route allows outbound traffic.

2. Load Balancing Layer

An Application Load Balancer (nosey-alb) distributes traffic across multiple EC2 instances.
It includes:

A listener on port 80

A health-checked target group (nosey-tg)

An ALB security group allowing inbound HTTP traffic

3. Compute Layer

The compute layer is built using:

A Launch Template defining AMI, instance type, and user data

An Auto Scaling Group (nosey-asg) spanning both public subnets

Desired capacity: 2

Minimum capacity: 1

Maximum capacity: 3

Instances automatically registered into the ALB target group

4. Autoscaling Policies

Two CloudWatch alarms dynamically adjust capacity:

Scale OUT if CPU > 70% for 2 consecutive periods

Scale IN if CPU < 30% for 2 consecutive periods

Policies use ChangeInCapacity adjustments for predictable behavior

5. Observability Layer

A complete observability pipeline was implemented:

CloudWatch Dashboard showing:

ASG desired vs. in-service capacity

ALB request count

CloudWatch Log Group (/nosey/app) with 14-day retention

Monitoring aligned with real-world operational expectations

6. Security

Security groups were tightly scoped:

ALB SG: Accepts inbound 80 from anywhere

EC2 SG: Accepts inbound only from ALB SG

Following least-privilege principles

Deployment Instructions
Prerequisites

Make sure you have:

Terraform installed

AWS CLI configured (aws configure)

IAM permissions for EC2, ALB, VPC, ASG, and CloudWatch

A working terminal or VS Code setup

Deploy the Environment

Run:

terraform init
terraform apply


Enter yes when prompted.

Destroy the Environment

To avoid recurring AWS costs:

terraform destroy


Enter yes.

Cost Awareness

This environment uses:

EC2 Instances

ALB

CloudWatch metrics & logs

These do incur cost if left running.

Destroying the stack removes all resources and prevents charges.

Free or nearly-free resources:

VPC

Subnets

Security groups

Route tables

Future Roadmap (If This Were a Real Client)

If Nosey Analytics expanded this project, the next logical enhancements would be:

Private subnets + NAT Gateways

RDS relational database

S3 static asset hosting

ACM SSL certificates

Route 53 DNS management

WAF

VPC Endpoints for private AWS traffic

ECS Fargate or EKS migration

GitHub Actions CI/CD deployment pipeline

These changes would evolve this environment into a fully production-grade system.