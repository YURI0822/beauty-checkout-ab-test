# mart.experiment_session: 배정 이후 이벤트가 있는 세션 1행, 보조·가드레일 지표용 (장바구니→주문서, 추천 노출·클릭·담기)
create or replace table mart.experiment_session as
with e as (                                                        # 필요한 값만 펼침
  select
      concat(user_pseudo_id, '-', cast((select value.int_value from unnest(event_params) where key = 'ga_session_id') as string)) as session_key
      ,user_id
      ,event_name
      ,datetime(timestamp_micros(event_timestamp), 'Asia/Seoul')   as event_datetime
      ,(select value.string_value from unnest(user_properties) where key = 'experiment_variant') as variant      # 배정 이후 이벤트에만 있음
      ,(select value.string_value from unnest(event_params) where key = 'add_source')            as add_source
    from raw.events_exp
)
select
    session_key
    ,max(user_id)                                                   as user_id       # 세션 안의 user_id로 보정
    ,max(variant)                                                   as variant
    ,min(event_datetime)                                            as session_start
    ,if(countif(event_name = 'view_cart') > 0, 1, 0)                as f_view_cart
    ,if(countif(event_name = 'view_cart_recommendation') > 0, 1, 0) as f_rec_view
    ,if(countif(event_name = 'select_cart_recommendation') > 0, 1, 0) as f_rec_click
    ,if(countif(event_name = 'add_to_cart' and add_source = 'cart') > 0, 1, 0) as f_rec_add
    ,if(countif(event_name = 'begin_checkout') > 0, 1, 0)           as f_checkout
    ,if(countif(event_name = 'purchase') > 0, 1, 0)                 as f_purchase    # 세션 단위라 purchase 중복 전송 영향 없음
  from e
 group by 1
having variant is not null                                          # 배정 이후 세션만 (variant = 위에서 만든 max(variant) 별칭)
