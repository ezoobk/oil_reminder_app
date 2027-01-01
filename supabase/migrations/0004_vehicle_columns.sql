-- عدّاد (Addad) — الهجرة الرابعة: الزبون لا يكتب العداد مباشرة
-- شغّلها بعد 0003_car_sync.sql. تشغيلها مرة ثانية آمن.
--
-- العداد الحالي يُحسب على الخادم من odometer_readings («القراءة الأعلى تفوز»).
-- كانت صلاحية تعديل vehicles تشمل كل الأعمدة، فيستطيع أي طرف يحمل رمز الدخول
-- أن يكتب current_odometer_km بنفسه ويتجاوز القاعدة. التطبيق لا يفعل ذلك،
-- وهذه الهجرة تمنعه على الخادم أيضاً.

revoke insert, update on public.vehicles from authenticated;

-- الأعمدة التي يرسلها التطبيق (CarOutbox.vehicleRow) ومعها deleted_at للحذف الناعم.
-- current_odometer_km و odometer_updated_at و created_at و updated_at ليست منها.
grant insert (id, owner_id, make, model, manufacture_year, nickname,
              plate_number, vin, oil_brand, oil_viscosity,
              last_change_odometer_km, last_change_date, interval_km,
              interval_months, insurance_expiry, inspection_expiry,
              road_tax_expiry, early_warning_days, early_warning_km,
              reminder_hour, reminder_minute, weekly_check_in, deleted_at),
      update (id, owner_id, make, model, manufacture_year, nickname,
              plate_number, vin, oil_brand, oil_viscosity,
              last_change_odometer_km, last_change_date, interval_km,
              interval_months, insurance_expiry, inspection_expiry,
              road_tax_expiry, early_warning_days, early_warning_km,
              reminder_hour, reminder_minute, weekly_check_in, deleted_at)
  on public.vehicles to authenticated;
