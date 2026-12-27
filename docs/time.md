2026_11_10_23_34_59: Khởi tạo repository
2026_11_11_00_03_25: Thêm mẫu Terraform xxxx và workflow dùng chung, lấy secret từ Doppler
2026_11_11_00_06_38: Thêm bước terraform plan cho Pull Request và comment kết quả plan
2026_11_11_00_07_11: Hoàn tác bước terraform plan vừa thêm
2026_11_11_00_09_35: In kết quả terraform plan lên Pull Request, không tạo file
2026_11_11_00_25_10: Thêm module Hookdeck chuyển webhook sang Telegram, bật Dependabot
2026_11_11_00_29_24: Ghi rõ luồng Telegram qua Hookdeck, báo lỗi khi không kết nối được Doppler
2026_11_11_00_52_10: Tự đặt workspace Terraform Cloud sang chế độ Local trước khi init
2026_11_11_00_54_07: Chuyển script Terraform vào scripts/terraform
2026_11_11_00_56_08: Dependabot nâng cấp 5 GitHub Actions
2026_11_11_01_01_45: Thêm luồng Jira → Telegram: tự tạo webhook Jira trỏ về Hookdeck
2026_11_11_01_27_16: Dùng chung bot và destination Telegram, thêm retry rule
2026_11_11_01_35_56: Thêm luồng GitHub → Telegram và Doppler → Telegram
2026_11_11_01_53_14: Hỗ trợ gửi tin vào topic Telegram (message_thread_id) cho mọi luồng
2026_11_11_02_01_22: Sửa lỗi apply: bỏ giá trị rỗng khỏi env của transformation
2026_11_11_02_10_00: Theo dõi đúng project Doppler nghia-vip-pro-infra
2026_11_11_02_25_47: Chuyển script Terraform sang scripts/infra/terraform
2026_11_11_02_33_58: Kiểm tra chữ ký webhook Jira tại Hookdeck
2026_11_11_02_41_57: Tự tạo topic Telegram còn thiếu và lưu thread id vào Doppler
2026_11_11_02_54_11: Dùng một nhóm Telegram chung qua biến TELEGRAM_CHAT_ID
2026_11_11_03_04_38: Quản lý enabled_configs của webhook Doppler trong code
2026_11_11_19_49_04: Tạo 3 project Neon bằng Terraform: nghia-vip-pro-mot, -hai, -ba
2026_11_11_19_58_11: Thêm ghi chú về thứ tự merge request (feature → dev → stg → main)
2026_11_11_20_04_36: Chạy terraform plan khi có Pull Request vào dev, stg, main
2026_11_11_20_08_13: Bỏ -no-color và bước in plan lên Pull Request, xem plan trong log CI/CD
2026_11_11_20_10_52: Bỏ quyền pull-requests: write không còn dùng
2026_11_11_20_18_12: Thêm dòng kẻ ━━━ vào thông báo Jira trên Telegram
2026_11_11_21_39_11: Thêm icon cho các dòng chi tiết thông báo Jira trên Telegram
2026_11_11_23_54_07: Thêm module Terraform Supabase cho 4 môi trường trên 2 tài khoản
2026_11_12_00_00_39: Tách biến Supabase theo từng môi trường (dev, stg, prod, test)
2026_11_12_07_25_10: Phân bổ lại tài khoản Supabase: tài khoản B cho dev, stg; tài khoản A cho prod, test
2026_11_12_23_14_08: Đổi tên các workflow Terraform thành terraform-*
2026_11_13_22_28_49: Thêm 4 project Neon cho service-feedback (dev, test, stg, prod)
2026_11_13_22_46_11: Thêm docs/time.md và hướng dẫn quy trình merge request
2026_11_13_23_04_21: Thêm workflow supabase-ids (chạy tay) để xem Project ID các project Supabase
2026_11_13_23_11_50: Workflow supabase-ids chạy mỗi ngày và gọi /auth/v1/authorize của 4 project Supabase
2026_11_29_10_56_46: Thêm test E2E Playwright với 5 user Supabase mỗi môi trường và workflow playwright-e2e, chặn chạy trên prod
2026_11_29_10_59_38: Thêm AGENTS.md hướng dẫn agent, thêm mã Terraform Azure (đang comment, chưa dùng)
2026_11_29_11_21_45: Tắt workflow terraform-azure (đổi tên thành .disabled) để không còn báo lỗi workflow không hợp lệ
2026_12_26_14_46_13: Rút gọn quy trình merge request: feature → main, Dependabot mở PR thẳng vào main
2026_12_26_15_16_02: Workflow supabase-ids không phụ thuộc Terraform Cloud, chạy 2 lần mỗi ngày và đọc thêm database
2026_12_26_15_16_02: Thêm migration dbmate cho service-feedback, chạy thử trong PR và tự chạy trên dev, test, stg
2026_12_26_15_33_01: Chuyển migration database sang thư mục database/migrations
2026_12_26_15_50_14: Thêm cấu hình Kong API Gateway: soạn bằng curl trên Kong tạm, Kong tự sinh file YAML
2026_12_26_16_00_25: Bỏ thư mục migrations thừa, migration nằm ngay trong database/migrations/<database>
2026_12_26_16_24_48: Thêm workflow gitleaks quét bí mật bị commit nhầm
2026_12_26_16_28_30: gitleaks: PR chỉ quét commit của PR, main quét toàn bộ lịch sử
2026_12_26_16_33_39: Thêm workflow Trivy tìm lỗ hổng thư viện, image và cấu hình không an toàn
2026_12_26_16_37_24: Kong: giới hạn 300 lần/phút mỗi IP, request tối đa 10 MB, trả lời sẵn favicon
2026_12_26_16_51_24: Cho web gửi góp ý qua Neon Data API bằng token Supabase
2026_12_26_17_01_20: Tự bật Neon Data API trên dev, test, stg khi merge, dùng token đăng nhập của Supabase
2026_12_26_17_16_02: Bật đăng nhập ẩn danh trên Supabase dev, test, stg để khách gửi được góp ý
2026_12_26_17_30_00: Tự gửi thử góp ý trên dev sau mỗi lần migrate
2026_12_26_17_35_06: Sửa lỗi gửi góp ý bị từ chối do thiếu quyền schema auth của Neon
2026_12_26_17_49_14: Góp ý lấy mã user thẳng từ token, sửa lỗi gửi lúc được lúc không
2026_12_26_17_59_13: Gửi góp ý qua Kong: /dev, /test, /stg
2026_12_26_18_07_24: Tự deploy Kong lên Render qua Render API
2026_12_26_18_14_26: Deploy Render: chờ được cả khi Render đang bận bản khác
2026_12_26_18_26_34: Khoá action bên ngoài theo mã commit
2026_12_26_18_33_25: Mở góp ý cho prod: đăng nhập ẩn danh và /prod/feedback
2026_12_26_18_41_44: Bảng lưu cài đặt của user, chỉ user đã đăng nhập
2026_12_26_18_41_44: Thêm project Neon service-user-setting lưu cài đặt của user
2026_12_26_18_52_13: Quy tắc Sonar: PR phải 0 lỗi trước khi nhờ approve
2026_12_26_18_55_57: Cài đặt của user qua Kong, và thử tự động cả hai API trên dev, test, stg
2026_12_26_19_07_32: Test API góp ý và cài đặt của user bằng Playwright, thay script curl
2026_12_26_19_17_18: Tạo database lưu tiến độ ôn thi xe máy và cho trang motorbike đăng nhập Google ở dev
2026_12_26_19_25_22: Trang motorbike gọi được đăng nhập, tiến độ, cài đặt và góp ý qua Kong
2026_12_26_19_53_00: Che ID Supabase và Neon trong log Terraform
2026_12_26_20_01_10: Rút gọn cấu hình Kong, chỉ ghi giá trị khác mặc định
2026_12_26_21_45_13: Sửa tiêu đề thư xác nhận và đặt lại mật khẩu sang tiếng Việt (sai tên khoá Supabase)
2026_12_26_21_52_54: Tự động thử đăng ký bằng email trên dev, đọc thư xác nhận từ Gmail gửi thư
2026_12_27_00_02_25: Tách cấu hình Kong thành mỗi API một file, tự ghép lại cho Kong; PR cho xem trước thay đổi trên Kong
