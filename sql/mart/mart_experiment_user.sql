# mart.experiment_user: 배정 고객 1행, 배정 이후 실험 기간 구매·공헌이익과 실험 종료 후 재구매
create or replace table mart.experiment_user as
with a as (                                                        # 배정 고객 + 배정 시점 고객 그룹
  select
      ea.user_id
      ,ea.variant
      ,ea.assigned_datetime
      ,ea.platform
      ,ea.cart_value_at_assignment
      ,ea.free_shipping_remaining_at_assignment                   as remaining
      ,case
         when u.first_online_purchase_date < date(ea.assigned_datetime) then '온라인 재구매'
         else '온라인 첫 구매'
       end                                                         as customer_group
      ,case
         when u.first_online_purchase_date < date(ea.assigned_datetime) then '온라인 이용'
         when u.first_store_purchase_date  < date(ea.assigned_datetime) then '매장 전용'
         else '신규'
       end                                                         as customer_type
    from raw.experiment_assignment ea
    left
    join raw.users u
      on ea.user_id = u.user_id
),
ret as (                                                           # 주문 상품별 반품 수량
  select
      order_id
      ,item_id
      ,sum(quantity)                                               as ret_qty
    from raw.returns_exp
   group by 1, 2
),
item as (                                                          # 주문별 마진 (반품 수량은 매출·마진에서 제외)
  select
      oi.order_id
      ,sum(oi.price * (oi.quantity - coalesce(r.ret_qty, 0)) * p.margin_rate) as margin
      ,sum(oi.quantity)                                            as n_qty
      ,sum(coalesce(r.ret_qty, 0))                                 as n_ret
    from raw.order_items_exp oi
    join raw.products p
      on oi.item_id = p.item_id
    left
    join ret r
      on oi.order_id = r.order_id
     and oi.item_id  = r.item_id
   group by 1
),
o as (                                                             # 배정 이후 주문 + 주문 공헌이익 (사내 공식)
  select
      a.user_id
      ,ord.order_id
      ,ord.item_amount
      ,ord.shipping_fee
      ,i.n_qty
      ,i.n_ret
      ,i.margin + ord.shipping_fee - 3500 - 3000 * i.n_ret         as contrib   # 마진 + 배송비 수입 - 물류비 - 반품 회수비
      ,ord.order_datetime < '2026-09-21'                           as in_exp    # 실험 기간 주문이면 true, 재구매 관찰 기간이면 false
    from a
    join raw.orders_exp ord
      on a.user_id = ord.user_id
     and ord.order_datetime >= a.assigned_datetime                  # 배정 이후 주문만
    join item i
      on ord.order_id = i.order_id
)
select
    a.user_id
    ,a.variant
    ,a.assigned_datetime
    ,a.platform
    ,a.cart_value_at_assignment
    ,a.remaining
    ,a.customer_group
    ,a.customer_type
    ,if(countif(o.in_exp) > 0, 1, 0)                                as conv           # 주지표: 실험 기간 구매 여부
    ,countif(o.in_exp)                                              as n_orders
    ,coalesce(sum(if(o.in_exp, o.item_amount, 0)), 0)               as item_amount
    ,coalesce(sum(if(o.in_exp, o.shipping_fee, 0)), 0)              as shipping_rev
    ,coalesce(sum(if(o.in_exp, o.contrib, 0)), 0)                   as contrib        # 최종 판단: 고객당 공헌이익 (미구매 = 0)
    ,coalesce(sum(if(o.in_exp, o.n_qty, 0)), 0)                     as n_qty
    ,coalesce(sum(if(o.in_exp, o.n_ret, 0)), 0)                     as n_ret
    ,countif(o.in_exp and o.item_amount >= 30000)                   as n_free_orders  # 무료배송 주문 수
    ,if(countif(not o.in_exp) > 0, 1, 0)                            as repurchase     # 실험 종료 후 30일 안에 구매
  from a
  left
  join o
    on a.user_id = o.user_id
 group by 1, 2, 3, 4, 5, 6, 7, 8
