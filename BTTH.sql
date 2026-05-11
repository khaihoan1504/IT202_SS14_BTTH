use RikkeiClinic;
/*
 * - Đầu vào: Cần biết ai mua (ma_bn), mua cái gì (ma_sp), và mua bao nhiêu (so_luong).
 * - Đầu ra: Dùng OUT p_status để máy trả về thông báo chữ (Thành công/Thất bại).
 * 
 * - Cách làm: Gom tất cả việc trừ kho và trừ tiền vào một "cụm" (Transaction).
 * - Logic đơn giản: 
 *    1. Lấy thông tin giá, tồn kho, số dư ví ra để so sánh.
 *    2. Nếu kho thiếu -> Dừng, Rollback.
 *    3. Nếu ví khóa hoặc không đủ tiền -> Dừng, Rollback.
 *    4. Nếu mọi thứ đều ổn -> Trừ kho và Trừ tiền cùng lúc -> Chốt (Commit).
 * - Mục tiêu: Không bao giờ có chuyện bị trừ tiền mà kho không giảm, hoặc ngược lại.
 */
delimiter //
create procedure ProcessEquipmentPurchase(
    in p_patient_id int,
    in p_product_id int,
    in p_quantity int,
    out p_status varchar(255)
)
begin
    declare v_ton_kho int;
    declare v_gia_ban decimal(18,2);
    declare v_so_du decimal(18,2);
    declare v_trang_thai_vi varchar(20);
    declare v_tong_tien decimal(18,2);
    declare exit handler for sqlexception
    begin
        rollback;
        set p_status = 'Thất bại: Lỗi hệ thống bất ngờ';
    end;
    start transaction;
    select stock, price into v_ton_kho, v_gia_ban from Products where product_id = p_product_id;
    select balance, status into v_so_du, v_trang_thai_vi from Wallets where patient_id = p_patient_id;
    if v_ton_kho is null then
        set p_status = 'Thất bại: Sản phẩm không tồn tại';
        rollback;
    elseif p_quantity > v_ton_kho then
        set p_status = 'Thất bại: Kho không đủ sản phẩm';
        rollback;
    elseif v_trang_thai_vi = 'Inactive' then
        set p_status = 'Thất bại: Ví đang bị khóa';
        rollback;
    else
        set v_tong_tien = p_quantity * v_gia_ban;
        if v_so_du < v_tong_tien then
            set p_status = 'Thất bại: Số dư ví không đủ';
            rollback;
        else
            update Products set stock = stock - p_quantity where product_id = p_product_id;
            update Wallets set balance = balance - v_tong_tien where patient_id = p_patient_id;
            commit;
            set p_status = 'Thành công: Đã xử lý đơn hàng';
        end if;
    end if;
end //

delimiter ;

-- KIỂM THỬ 4 KỊCH BẢN
set @ket_qua = '';

-- 1. Mua hàng hợp lệ (Phải nạp thêm tiền cho BN 1 hoặc chọn món rẻ hơn)
-- Giả sử BN 1 nạp thêm tiền để đủ 850k mua máy đo huyết áp
update Wallets set balance = 1000000 where patient_id = 1;
call ProcessEquipmentPurchase(1, 1, 1, @ket_qua);
select @ket_qua as 'Kịch bản 1';

-- 2. Lỗi Out of stock (Kho có 20, mua 50 cái)
call ProcessEquipmentPurchase(1, 1, 50, @ket_qua);
select @ket_qua as 'Kịch bản 2';

-- 3. Lỗi Insufficient funds (Ví BN 2 có 50k, mua đồ 850k)
call ProcessEquipmentPurchase(2, 1, 1, @ket_qua);
select @ket_qua as 'Kịch bản 3';

-- 4. Lỗi Locked Account (Ví BN 3 đang bị Inactive)
call ProcessEquipmentPurchase(3, 1, 1, @ket_qua);
select @ket_qua as 'Kịch bản 4';