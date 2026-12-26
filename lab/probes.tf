# Each probe tries every other VPC, IPv6 and IPv4 egress, and IMDSv1. The results
# go to the console output, so the lab needs no login, key or SSM endpoint:
#   aws ec2 get-console-output --latest --instance-id ID --output text | grep LAB-PROBE

data "aws_ssm_parameter" "ami" {
  count = var.probes ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-arm64"
}

resource "aws_security_group" "probe" {
  for_each    = local.probes
  name        = "lab-probe"
  description = "Lab probe: test port from the lab networks only"
  vpc_id      = module.spoke[each.key].vpc_id
  tags        = { Name = "lab-probe-${each.key}" }
}

resource "aws_vpc_security_group_ingress_rule" "probe" {
  for_each          = local.probes
  security_group_id = aws_security_group.probe[each.key].id
  description       = "Test port from the lab networks"
  cidr_ipv4         = local.supernet
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
}

# Open on purpose: the test is about routes, so a security group must not be
# what blocks the traffic.
resource "aws_vpc_security_group_egress_rule" "ipv4" {
  for_each          = local.probes
  security_group_id = aws_security_group.probe[each.key].id
  description       = "Any IPv4, to prove that routes block it"
  #trivy:ignore:AWS-0104 Open on purpose, see above.
  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "-1"
}

resource "aws_vpc_security_group_egress_rule" "ipv6" {
  for_each          = local.probes
  security_group_id = aws_security_group.probe[each.key].id
  description       = "Any IPv6"
  #trivy:ignore:AWS-0104 Open on purpose, see above.
  cidr_ipv6   = "::/0"
  ip_protocol = "-1"
}

# Separate from the instances so that each script can list every address.
resource "aws_network_interface" "probe" {
  for_each           = local.probes
  subnet_id          = module.spoke[each.key].private_subnet_ids[var.availability_zones[0]]
  security_groups    = [aws_security_group.probe[each.key].id]
  ipv6_address_count = 1
  tags               = { Name = "lab-probe-${each.key}" }
}

resource "aws_instance" "probe" {
  for_each      = local.probes
  ami           = data.aws_ssm_parameter.ami[0].insecure_value
  instance_type = "t4g.nano"

  primary_network_interface {
    network_interface_id = aws_network_interface.probe[each.key].id
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
    volume_size = 8
  }

  credit_specification {
    cpu_credits = "standard" # Never charge for burst.
  }

  user_data_replace_on_change = true
  user_data = templatefile("${path.module}/probe.sh.tftpl", {
    name    = each.key
    targets = { for k, eni in aws_network_interface.probe : k => eni.private_ip if k != each.key }
  })

  tags = { Name = "lab-probe-${each.key}" }

  lifecycle {
    ignore_changes = [ami]
  }
}
