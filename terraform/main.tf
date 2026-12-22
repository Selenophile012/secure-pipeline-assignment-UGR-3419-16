
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "student_data" {
  bucket = "student-data-security-assignment-demo"
}

resource "aws_s3_bucket_public_access_block" "student_data" {
  bucket = aws_s3_bucket.student_data.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "student_data" {
  bucket = aws_s3_bucket.student_data.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_kms_key" "student_data" {
  description             = "KMS key for university student data"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EnableAccountRootPermissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      }
    ]
  })
}



resource "aws_s3_bucket_server_side_encryption_configuration" "student_data" {
  bucket = aws_s3_bucket.student_data.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.student_data.arn
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "student_data" {
  bucket = aws_s3_bucket.student_data.id

  rule {
    id     = "expire-old-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket" "student_data_logs" {
  bucket = "student-data-security-assignment-logs-demo"
}

resource "aws_s3_bucket_public_access_block" "student_data_logs" {
  bucket = aws_s3_bucket.student_data_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_logging" "student_data" {
  bucket        = aws_s3_bucket.student_data.id
  target_bucket = aws_s3_bucket.student_data_logs.id
  target_prefix = "access-logs/"
}

resource "aws_s3_bucket_notification" "student_data" {
  bucket      = aws_s3_bucket.student_data.id
  eventbridge = true
}

resource "aws_s3_bucket" "student_data_replica" {
  provider = aws.replica
  bucket   = "student-data-security-assignment-replica-demo"
}

resource "aws_s3_bucket_public_access_block" "student_data_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.student_data_replica.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "student_data_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.student_data_replica.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_iam_role" "replication" {
  name = "student-data-replication-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "s3.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "replication" {
  name = "student-data-replication-policy"
  role = aws_iam_role.replication.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetReplicationConfiguration",
          "s3:ListBucket"
        ]
        Resource = aws_s3_bucket.student_data.arn
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObjectVersionForReplication",
          "s3:GetObjectVersionAcl",
          "s3:GetObjectVersionTagging"
        ]
        Resource = "${aws_s3_bucket.student_data.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ReplicateObject",
          "s3:ReplicateDelete",
          "s3:ReplicateTags"
        ]
        Resource = "${aws_s3_bucket.student_data_replica.arn}/*"
      }
    ]
  })
}

resource "aws_s3_bucket_replication_configuration" "student_data" {
  depends_on = [
    aws_s3_bucket_versioning.student_data,
    aws_s3_bucket_versioning.student_data_replica
  ]

  bucket = aws_s3_bucket.student_data.id
  role   = aws_iam_role.replication.arn

  rule {
    id     = "replicate-student-data"
    status = "Enabled"

    filter {}

    destination {
      bucket = aws_s3_bucket.student_data_replica.arn
    }
  }
}
