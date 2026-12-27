# Đổi tên môi trường test thành localhost: giữ nguyên project, user và cấu hình, chỉ đổi tên.
# Thiếu khối này thì Terraform xoá project cũ rồi tạo project mới.

moved {
  from = module.test
  to   = module.localhost
}
