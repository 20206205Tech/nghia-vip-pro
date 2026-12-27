# Đổi tên môi trường test thành localhost: giữ nguyên project và dữ liệu, chỉ đổi tên.
# Thiếu các khối này thì Terraform xoá project cũ rồi tạo project mới.

moved {
  from = neon_project.this["service-feedback-test"]
  to   = neon_project.this["service-feedback-localhost"]
}

moved {
  from = neon_project.this["service-user-setting-test"]
  to   = neon_project.this["service-user-setting-localhost"]
}

moved {
  from = neon_project.this["service-motorbike-test"]
  to   = neon_project.this["service-motorbike-localhost"]
}
