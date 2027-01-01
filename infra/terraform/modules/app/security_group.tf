# Inbound 80 and 443 from anywhere, as separate rule resources (no inline
# ingress blocks). There is deliberately no SSH rule: the deploy
# targets (infra/scripts/with-ssh.sh) add and remove a port 22 rule for the operator's IP with the AWS
# CLI. That rule is not in Terraform state, so a normal plan leaves it alone.

resource "aws_security_group" "app" {
  name        = "${local.name}-web"
  description = "${local.name}: HTTP and HTTPS in, all out"
  vpc_id      = data.aws_vpc.default.id

  tags = {
    Name = "${local.name}-web"
  }
}

locals {
  web_ingress = {
    http_ipv4  = { port = 80, cidr_ipv4 = "0.0.0.0/0", cidr_ipv6 = null }
    http_ipv6  = { port = 80, cidr_ipv4 = null, cidr_ipv6 = "::/0" }
    https_ipv4 = { port = 443, cidr_ipv4 = "0.0.0.0/0", cidr_ipv6 = null }
    https_ipv6 = { port = 443, cidr_ipv4 = null, cidr_ipv6 = "::/0" }
  }
}

resource "aws_vpc_security_group_ingress_rule" "web" {
  for_each = local.web_ingress

  security_group_id = aws_security_group.app.id
  description       = each.key
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = each.value.cidr_ipv4
  cidr_ipv6         = each.value.cidr_ipv6
}

# Terraform removes the default allow-all egress rule from a new group,
# so add it back: the host pulls images, packages and Let's Encrypt
# certificates.
resource "aws_vpc_security_group_egress_rule" "all_ipv4" {
  security_group_id = aws_security_group.app.id
  description       = "all out (IPv4)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "all_ipv6" {
  security_group_id = aws_security_group.app.id
  description       = "all out (IPv6)"
  ip_protocol       = "-1"
  cidr_ipv6         = "::/0"
}
