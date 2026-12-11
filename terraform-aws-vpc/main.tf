### Module Main

provider "aws" {
  region = var.aws_region
}

# 1. VPC
resource "aws_vpc" "vpc" {
  cidr_block = var.vpc_cidr
  tags = {
    Name = "${var.vpc_name}-vpc"
  }
}

# 2. Subnets
resource "aws_subnet" "public" {
  for_each                = toset(var.azs)
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, index(var.azs, each.value))
  availability_zone       = "${var.aws_region}${each.value}"
  map_public_ip_on_launch = true
  tags = {
    Name = "${var.vpc_name}-public-${var.aws_region}${each.value}"
    Tier = "public"
  }
}

resource "aws_subnet" "private" {
  for_each                = toset(var.azs)
  vpc_id                  = aws_vpc.vpc.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, 15 - index(var.azs, each.value))
  availability_zone       = "${var.aws_region}${each.value}"
  map_public_ip_on_launch = false
  tags = {
    Name = "${var.vpc_name}-private-${var.aws_region}${each.value}"
    Tier = "private"
  }
}

# 3. Internet Gateway & NAT Gateways
resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.vpc.id
  tags = {
    Name = "${var.vpc_name}-igw"
  }
}

resource "aws_eip" "nat" {
  for_each = toset(var.azs)
  domain   = "vpc"
  tags = {
    Name = "${var.vpc_name}-eip-${var.aws_region}${each.value}"
  }
}

resource "aws_nat_gateway" "nat" {
  for_each      = toset(var.azs)
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id
  depends_on    = [aws_internet_gateway.gw]
  tags = {
    Name = "${var.vpc_name}-nat-${var.aws_region}${each.value}"
  }
}

# 4. Route Tables & Routes
# Public
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.vpc.id
  tags = {
    Name = "${var.vpc_name}-public"
  }
}

resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.gw.id
}

resource "aws_route_table_association" "public" {
  for_each       = toset(var.azs)
  subnet_id      = aws_subnet.public[each.key].id
  route_table_id = aws_route_table.public.id
}

# Private
resource "aws_route_table" "private" {
  for_each = toset(var.azs)
  vpc_id   = aws_vpc.vpc.id
  tags = {
    Name = "${var.vpc_name}-private-${var.aws_region}${each.value}"
  }
}

resource "aws_route" "private_nat" {
  for_each               = toset(var.azs)
  route_table_id         = aws_route_table.private[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.nat[each.key].id
}

resource "aws_route_table_association" "private" {
  for_each       = toset(var.azs)
  subnet_id      = aws_subnet.private[each.key].id
  route_table_id = aws_route_table.private[each.key].id
}
