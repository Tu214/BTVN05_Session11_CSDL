CREATE DATABASE RikkeiClinicDB;
USE RikkeiClinicDB;

/* 
PHẦN A: BẢN VẼ THIẾT KẾ KIẾN TRÚC HỆ THỐNG 

1. LUỒNG XỬ LÝ (SIMPLE FLOW):
   - Bước 1: Kiểm tra xem bệnh nhân có "hợp lệ" không (Nếu đã xuất viện thì không cho chuyển).
   - Bước 2: Nhờ "trợ lý" (Procedure Slave) đi tìm một chiếc giường trống tại khoa mới.
   - Bước 3: Nếu trợ lý báo hết giường -> Dừng lại và giữ nguyên giường cũ cho bệnh nhân.
   - Bước 4: Nếu có giường -> Thực hiện "đổi chỗ" (Xóa tên ở giường cũ, điền tên vào giường mới).

2. THIẾT KẾ GIAO TIẾP (COMMUNICATION):
   - Master (Chính): TransferPatientDept -> Người điều phối, ra lệnh và báo cáo kết quả.
   - Slave (Phụ): FindAvailableBed -> Người thực thi việc dò tìm, trả mã giường về cho Master.
   - Phương án: Master khai báo một biến tạm để "hứng" kết quả từ Slave trả về.

*/

-- PHẦN B: TRIỂN KHAI MÃ NGUỒN

-- 1. THỦ TỤC PHỤ: ĐI TÌM GIƯỜNG TRỐNG 
DROP PROCEDURE IF EXISTS FindAvailableBed;
DELIMITER //
CREATE PROCEDURE FindAvailableBed(
    IN p_dept_id INT,   
    OUT p_found_bed_id INT  
)
BEGIN
    -- Tìm 1 giường đầu tiên chưa có ai nằm (patient_id là NULL)
    SELECT bed_id INTO p_found_bed_id
    FROM Beds
    WHERE dept_id = p_dept_id AND patient_id IS NULL
    LIMIT 1;
END //
DELIMITER ;


-- 2. THỦ TỤC CHÍNH: ĐIỀU PHỐI CHUYỂN KHOA 
DROP PROCEDURE IF EXISTS TransferPatientDept;
DELIMITER //
CREATE PROCEDURE TransferPatientDept(
    IN p_patient_id INT,
    IN p_target_dept_id INT, 
    OUT p_new_bed_id INT,
    OUT p_message VARCHAR(255)
)
BEGIN
    -- Khai báo các biến tạm để xử lý 
    DECLARE v_status VARCHAR(20);
    DECLARE v_dept_name VARCHAR(100);
    DECLARE v_temp_bed_id INT;

    -- Mặc định mã giường trả về là trống
    SET p_new_bed_id = NULL;

    -- BƯỚC 1: Kiểm tra xem bệnh nhân đã xuất viện (Completed) chưa?
    SELECT status INTO v_status 
    FROM Appointments 
    WHERE patient_id = p_patient_id 
    ORDER BY appointment_date DESC LIMIT 1;

    IF v_status = 'Completed' THEN
        SET p_message = 'Lỗi: Bệnh nhân đã xuất viện, không thể thực hiện chuyển khoa.';
        
    ELSE
        -- BƯỚC 2: Lấy tên khoa mới và kiểm tra sự tồn tại
        SELECT dept_name INTO v_dept_name FROM Departments WHERE dept_id = p_target_dept_id;
        
        IF v_dept_name IS NULL THEN
            SET p_message = 'Lỗi: Mã khoa chuyển đến không tồn tại.';
        ELSE
            -- BƯỚC 3: Gọi trợ lý tìm giường ở khoa mới
            CALL FindAvailableBed(p_target_dept_id, v_temp_bed_id);

            -- BƯỚC 4: Nếu trợ lý báo hết giường
            IF v_temp_bed_id IS NULL THEN
                SET p_message = CONCAT('Từ chối: Khoa [', v_dept_name, '] hiện tại đã hết giường.');
            ELSE
                -- BƯỚC 5: Thực hiện đổi giường
                START TRANSACTION;
                    -- Xóa bệnh nhân khỏi giường hiện tại (giải phóng giường cũ)
                    UPDATE Beds SET patient_id = NULL WHERE patient_id = p_patient_id;
                    
                    -- Điền bệnh nhân vào giường mới tìm được
                    UPDATE Beds SET patient_id = p_patient_id WHERE bed_id = v_temp_bed_id;
                COMMIT;

                -- Trả kết quả thành công 
                SET p_new_bed_id = v_temp_bed_id;
                SET p_message = CONCAT('Thành công: Đã chuyển bệnh nhân đến giường ', v_temp_bed_id, ' (', v_dept_name, ')');
            END IF;
        END IF;
    END IF;
END //
DELIMITER ;

-- KỊCH BẢN KIỂM THỬ 

-- 1. Chuyển khoa thành công:
CALL TransferPatientDept(1, 2, @res_bed1, @res_msg1);
SELECT @res_bed1 AS 'Giường Mới', @res_msg1 AS 'Thông Báo';

-- 2. Bẫy hết giường trống:
CALL TransferPatientDept(1, 3, @res_bed2, @res_msg2);
SELECT @res_bed2 AS 'Giường Mới', @res_msg2 AS 'Thông Báo';

-- 3. Bẫy bệnh nhân đã xuất viện:
CALL TransferPatientDept(2, 1, @res_bed3, @res_msg3);
SELECT @res_bed3 AS 'Giường Mới', @res_msg3 AS 'Thông Báo';

-- 4. Chuyển vào mã khoa không tồn tại:
CALL TransferPatientDept(1, 999, @res_bed4, @res_msg4);
SELECT @res_bed4 AS 'Giường Mới', @res_msg4 AS 'Thông Báo';