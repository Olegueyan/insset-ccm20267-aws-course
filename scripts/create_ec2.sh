#!/usr/bin/env bash

set -e

######################################################################
# Variable definition
######################################################################

AWS_REGION="us-east-1"
INSTANCE_TYPE="t3.micro"
KEY_NAME="vockey"
AMI_NAME_PATTERN="al2023-ami-*-x86_64"
AMI_OWNER="amazon"
SG_NAME="launch-wizard-1"
INSTANCE_NAME="EC2-GR"

export AWS_DEFAULT_REGION="${AWS_REGION}"

######################################################################
# Get the AMI_ID
######################################################################

echo "Getting AMI Id..."

EC2_AMI_ID=$(aws ec2 describe-images \
  --owners "${AMI_OWNER}" \
  --filters "Name=name,Values=${AMI_NAME_PATTERN}" "Name=state,Values=available" \
  --query "sort_by(Images, &CreationDate)[-1].ImageId" \
  --output text)

echo "Got AMI Id: ${EC2_AMI_ID}"

######################################################################
# Get the VPC Id
######################################################################

echo "Getting VPC Id..."

EC2_VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=isDefault,Values=true" \
  --query "Vpcs[0].VpcId" \
  --output text)

echo "Got VPC Id: ${EC2_VPC_ID}"

######################################################################
# Get the Subnet Id within the VPC
######################################################################

echo "Getting Subnet Id..."

EC2_SUBNET_ID=$(aws ec2 describe-subnets \
  --filters "Name=vpc-id,Values=${EC2_VPC_ID}" \
  --query "Subnets[0].SubnetId" \
  --output text)

echo "Got Subnet Id: ${EC2_SUBNET_ID}"

######################################################################
# Get the Security groups Id
######################################################################

echo "Getting Security Group Id..."

EC2_SG_ID=$(aws ec2 describe-security-groups \
  --filters "Name=vpc-id,Values=${EC2_VPC_ID}" "Name=group-name,Values=${SG_NAME}" \
  --query "SecurityGroups[0].GroupId" \
  --output text)

echo "Got Security Group Id: ${EC2_SG_ID}"

######################################################################
### Provision EC2 Server
######################################################################

echo "Provisioning EC2 instance..."

EC2_INSTANCE_ID=$(aws ec2 run-instances \
  --image-id "${EC2_AMI_ID}" \
  --instance-type "${INSTANCE_TYPE}" \
  --key-name "${KEY_NAME}" \
  --subnet-id "${EC2_SUBNET_ID}" \
  --security-group-ids "${EC2_SG_ID}" \
  --associate-public-ip-address \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${INSTANCE_NAME}}]" \
  --query "Instances[0].InstanceId" \
  --output text)

aws ec2 wait instance-running --instance-ids "${EC2_INSTANCE_ID}"

EC2_PROVISION=$(aws ec2 describe-instances \
  --instance-ids "${EC2_INSTANCE_ID}" \
  --query "Reservations[0].Instances[0].{Id:InstanceId,Type:InstanceType,State:State.Name,PublicIP:PublicIpAddress,PrivateIP:PrivateIpAddress}" \
  --output json)

echo "Ec2 Instance ready, here are the details:"
echo "${EC2_PROVISION}"
