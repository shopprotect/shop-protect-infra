resource "aws_ecr_repository" "app" {
  for_each             = toset(["api", "web"])
  name                 = "shop-protect/${each.key}"
  image_tag_mutability = "MUTABLE" # a tag "main" acompanha o último merge

  image_scanning_configuration {
    scan_on_push = true
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each   = aws_ecr_repository.app
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Guarda as 15 imagens mais recentes"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 15
      }
      action = { type = "expire" }
    }]
  })
}
