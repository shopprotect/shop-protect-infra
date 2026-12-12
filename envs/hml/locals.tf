locals {
  name = "shop-protect-hml"
  azs  = ["${var.region}a", "${var.region}b"]

  vpc_cidr        = "10.20.0.0/16"
  public_subnets  = ["10.20.0.0/24", "10.20.1.0/24"]
  private_subnets = ["10.20.10.0/24", "10.20.11.0/24"]

  # Rotas que vão para a API; o resto vai para o front (ADR 007 da API).
  api_paths = ["/api/*", "/v1/*", "/health/*", "/openapi/*"]

  container_port = 8080
}
