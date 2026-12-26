locals {
  # arn:aws:ec2:REGION:ACCOUNT:transit-gateway/ID -> arn:aws:ec2:REGION:ACCOUNT
  ec2_arn_prefix = split(":transit-gateway/", aws_ec2_transit_gateway.this.arn)[0]
}

resource "aws_iam_role" "automation" {
  count                = var.automation == null ? 0 : 1
  name                 = "${var.name}-attachments"
  description          = "Connects attachments to the Transit Gateway. Cannot change the gateway, its route tables or anything else."
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = sort(tolist(var.automation.principal_arns)) }
      Condition = { StringEquals = { "aws:PrincipalOrgID" = var.automation.organization_id } }
    }]
  })

  tags = var.tags
}

resource "aws_iam_role_policy" "automation" {
  count = var.automation == null ? 0 : 1
  name  = "attachments"
  role  = aws_iam_role.automation[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ConnectAttachments"
        Effect = "Allow"
        Action = [
          "ec2:AcceptTransitGatewayVpcAttachment",
          "ec2:AssociateTransitGatewayRouteTable",
          "ec2:DisassociateTransitGatewayRouteTable",
          "ec2:EnableTransitGatewayRouteTablePropagation",
          "ec2:DisableTransitGatewayRouteTablePropagation",
        ]
        Resource = concat(
          ["${local.ec2_arn_prefix}:transit-gateway-attachment/*"],
          [for t in aws_ec2_transit_gateway_route_table.segment : t.arn],
          [aws_ec2_transit_gateway_route_table.quarantine.arn],
        )
      },
      {
        Sid      = "TagAttachments"
        Effect   = "Allow"
        Action   = ["ec2:CreateTags", "ec2:DeleteTags"]
        Resource = "${local.ec2_arn_prefix}:transit-gateway-attachment/*"
      },
      {
        # These read actions do not support resource-level permissions.
        Sid    = "Read"
        Effect = "Allow"
        Action = [
          "ec2:DescribeTransitGateways",
          "ec2:DescribeTransitGatewayAttachments",
          "ec2:DescribeTransitGatewayRouteTables",
          "ec2:DescribeTransitGatewayVpcAttachments",
          "ec2:GetTransitGatewayRouteTableAssociations",
          "ec2:GetTransitGatewayRouteTablePropagations",
        ]
        Resource = "*"
      },
    ]
  })
}
