resource "aws_s3_bucket" "student_data" {
  bucket = "student-data-security-assignment-demo"
}

resource "aws_s3_bucket_acl" "student_data_acl" {
  bucket = aws_s3_bucket.student_data.id
  acl    = "public-read"
}