// 다먹음 Firestore 보안 규칙 테스트
//
// 실행: cd firestore-tests && npm test
// (Firestore 에뮬레이터를 띄워서 검사. 실제 서버(mp-agency) 데이터는 건드리지 않음)
//
// ✅ 앱이 실제로 하는 일은 통과하는지
// ⛔ 다른 사람 데이터를 고치는 공격은 막히는지
import { readFileSync } from 'node:fs';
import { after as afterAll, before as beforeAll, beforeEach, describe, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteDoc,
  doc,
  getDoc,
  runTransaction,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

let env;

const BUYER = 'buyer1';
const OTHER_BUYER = 'buyer2';
const SELLER = 'seller1';
const OTHER_SELLER = 'seller2';

const hoursFromNow = (h) => Timestamp.fromMillis(Date.now() + h * 3600_000);

const product = (over = {}) => ({
  storeId: 'store-seller1',
  name: '버터 크루아상',
  category: 'BAKERY',
  originalPrice: 3500,
  discountPrice: 1500,
  stockQuantity: 3,
  initialStock: 5,
  status: 'ON_SALE',
  saleEndAt: hoursFromNow(2),
  ...over,
});

const reservation = (over = {}) => ({
  reservationNumber: 'R-1',
  pickupCode: '1234',
  userId: BUYER,
  storeId: 'store-seller1',
  storeOwnerId: SELLER,
  productId: 'p1',
  product: { name: '버터 크루아상', saleEndAt: hoursFromNow(2) },
  quantity: 1,
  unitOriginalPrice: 3500,
  unitDiscountPrice: 1500,
  status: 'RESERVED',
  cancelledAt: null,
  pickedUpAt: null,
  expiredAt: null,
  cancelReason: null,
  pickupReminded: false,
  ...over,
});

const db = (uid) =>
  uid ? env.authenticatedContext(uid).firestore() : env.unauthenticatedContext().firestore();

/** 규칙을 끄고 바탕 데이터 넣기 */
async function seed(fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}

/** 앱처럼 한 트랜잭션에서: 재고 줄이기 + 예약 만들기 */
const reserveTx = (uid, id, data, stock = 3 - data.quantity, status = stock === 0 ? 'SOLD_OUT' : 'ON_SALE', pid = 'p1') => {
  const f = db(uid);
  return runTransaction(f, async (tx) => {
    await tx.get(doc(f, 'products', pid));
    tx.update(doc(f, 'products', pid), { stockQuantity: stock, status, lastReservationId: id });
    tx.set(doc(f, 'reservations', id), data);
  });
};

/** 앱처럼 한 트랜잭션에서: 예약 취소 + 재고 돌려놓기 */
const cancelTx = (uid, id, stock, status = 'ON_SALE', fields = {}) => {
  const f = db(uid);
  return runTransaction(f, async (tx) => {
    await tx.get(doc(f, 'products', 'p1'));
    tx.update(doc(f, 'products', 'p1'), { stockQuantity: stock, status, lastReservationId: id });
    tx.update(doc(f, 'reservations', id), {
      status: 'CANCELLED', cancelReason: 'CUSTOMER_SIMPLE', cancelledAt: Timestamp.now(), ...fields,
    });
  });
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-damukeum',
    firestore: { rules: readFileSync('../firestore.rules', 'utf8') },
  });
});

afterAll(async () => env?.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await seed(async (f) => {
    await setDoc(doc(f, 'users', BUYER), { role: 'CUSTOMER', status: 'ACTIVE', nickname: '손님' });
    await setDoc(doc(f, 'users', SELLER), { role: 'SELLER', status: 'ACTIVE', storeName: '신구 베이커리' });
    await setDoc(doc(f, 'users', OTHER_SELLER), { role: 'SELLER', status: 'ACTIVE', storeName: '다른 가게' });
    await setDoc(doc(f, 'stores', 'store-seller1'), { ownerId: SELLER, name: '신구 베이커리' });
    await setDoc(doc(f, 'stores', 's1'), { ownerId: null, name: '신구 베이커리' });
    await setDoc(doc(f, 'products', 'p1'), product());
    await setDoc(doc(f, 'reservations', 'r1'), reservation());
  });
});

// ───────── 둘러보기 ─────────
describe('손님(로그인 전) 둘러보기', () => {
  test('✅ 로그인 없이 상품·매장 보기', async () => {
    await assertSucceeds(getDoc(doc(db(null), 'products', 'p1')));
    await assertSucceeds(getDoc(doc(db(null), 'stores', 'store-seller1')));
  });
  test('⛔ 로그인 없이 예약·회원 정보 보기', async () => {
    await assertFails(getDoc(doc(db(null), 'reservations', 'r1')));
    await assertFails(getDoc(doc(db(null), 'users', BUYER)));
  });
});

// ───────── 회원 ─────────
describe('회원 정보', () => {
  test('✅ 가입(본인 문서 만들기)', async () => {
    await assertSucceeds(
      setDoc(doc(db('new1'), 'users', 'new1'), { role: 'CUSTOMER', status: 'ACTIVE', nickname: '새손님' }),
    );
  });
  test('⛔ 가입하면서 관리자 같은 다른 역할·상태 넣기', async () => {
    await assertFails(setDoc(doc(db('new2'), 'users', 'new2'), { role: 'ADMIN' }));
    await assertFails(setDoc(doc(db('new3'), 'users', 'new3'), { role: 'CUSTOMER', status: 'VIP' }));
  });
  test('✅ 닉네임 바꾸기 · 탈퇴', async () => {
    await assertSucceeds(updateDoc(doc(db(BUYER), 'users', BUYER), { nickname: '바뀐이름' }));
    await assertSucceeds(updateDoc(doc(db(BUYER), 'users', BUYER), { status: 'WITHDRAWN' }));
  });
  test('⛔ 구매자가 사업자로 역할 바꾸기 · 남의 정보 보기', async () => {
    await assertFails(updateDoc(doc(db(BUYER), 'users', BUYER), { role: 'SELLER' }));
    await assertFails(getDoc(doc(db(BUYER), 'users', SELLER)));
  });
});

// ───────── 매장 ─────────
describe('매장', () => {
  test('✅ 사장님이 내 매장 만들기·고치기', async () => {
    await assertSucceeds(setDoc(doc(db(OTHER_SELLER), 'stores', 'store-seller2'), { ownerId: OTHER_SELLER, name: '다른 가게' }));
    await assertSucceeds(updateDoc(doc(db(SELLER), 'stores', 'store-seller1'), { description: '맛있어요' }));
  });
  test('✅ 같은 매장명으로 가입한 사장님이 예시 매장 맡기', async () => {
    await assertSucceeds(updateDoc(doc(db(SELLER), 'stores', 's1'), { ownerId: SELLER }));
  });
  test('⛔ 매장명이 다른 사장님·구매자가 예시 매장 가로채기', async () => {
    await assertFails(updateDoc(doc(db(OTHER_SELLER), 'stores', 's1'), { ownerId: OTHER_SELLER }));
    await assertFails(updateDoc(doc(db(BUYER), 'stores', 's1'), { ownerId: BUYER }));
  });
  test('⛔ 남의 매장 고치기 · 주인 없는 가짜 매장 만들기', async () => {
    await assertFails(updateDoc(doc(db(OTHER_SELLER), 'stores', 'store-seller1'), { name: '해킹' }));
    await assertFails(setDoc(doc(db(BUYER), 'stores', 'fake'), { ownerId: null, name: '가짜' }));
  });
});

// ───────── 상품 ─────────
describe('상품', () => {
  test('✅ 사장님이 내 매장에 상품 등록·수정', async () => {
    await assertSucceeds(setDoc(doc(db(SELLER), 'products', 'p2'), product()));
    await assertSucceeds(updateDoc(doc(db(SELLER), 'products', 'p1'), { discountPrice: 1200 }));
  });
  test('✅ 예시 매장에 예시 상품 채우기(로그인한 사람)', async () => {
    await assertSucceeds(setDoc(doc(db(BUYER), 'products', 'sp1'), product({ storeId: 's1', isSample: true })));
  });
  test('⛔ 남의 매장에 상품 올리기 · 예시 매장에 일반 상품 올리기', async () => {
    await assertFails(setDoc(doc(db(OTHER_SELLER), 'products', 'p3'), product()));
    await assertFails(setDoc(doc(db(BUYER), 'products', 'p4'), product({ storeId: 's1' })));
  });
  test('⛔ 할인가가 정가보다 비싼 상품', async () => {
    await assertFails(setDoc(doc(db(SELLER), 'products', 'p5'), product({ discountPrice: 9999 })));
  });
  test('✅ 손님 예약·취소 때 재고 바꾸기 (예약과 같은 트랜잭션)', async () => {
    await assertSucceeds(reserveTx(BUYER, 'r2', reservation({ quantity: 3 })));
    await assertSucceeds(cancelTx(BUYER, 'r2', 3));
  });
  test('⛔ 예약 없이 남의 상품 재고만 바꾸기 (품절로 만들기 공격)', async () => {
    await assertFails(updateDoc(doc(db(BUYER), 'products', 'p1'), { stockQuantity: 0, status: 'SOLD_OUT' }));
    await assertFails(updateDoc(doc(db(BUYER), 'products', 'p1'), { stockQuantity: 4, status: 'ON_SALE' }));
    // 이미 있는 예약 ID를 핑계로 대기
    await assertFails(
      updateDoc(doc(db(BUYER), 'products', 'p1'), { stockQuantity: 2, status: 'ON_SALE', lastReservationId: 'r1' }),
    );
    // 예약 취소 없이 재고 늘리기
    await assertFails(
      updateDoc(doc(db(BUYER), 'products', 'p1'), { stockQuantity: 4, status: 'ON_SALE', lastReservationId: 'r1' }),
    );
  });
  test('⛔ 예약 수량보다 재고를 더 줄이기 · 취소 때 더 늘리기', async () => {
    await assertFails(reserveTx(BUYER, 'r2', reservation({ quantity: 1 }), 0, 'SOLD_OUT'));
    await assertFails(cancelTx(BUYER, 'r1', 5));
  });
  test('⛔ 다른 상품 예약을 핑계로 이 상품 재고 줄이기', async () => {
    await seed((f) => setDoc(doc(f, 'products', 'p9'), product()));
    const f = db(BUYER);
    await assertFails(
      runTransaction(f, async (tx) => {
        await tx.get(doc(f, 'products', 'p9'));
        tx.update(doc(f, 'products', 'p9'), { stockQuantity: 2, status: 'ON_SALE', lastReservationId: 'r2' });
        tx.set(doc(f, 'reservations', 'r2'), reservation());
      }),
    );
  });
  test('⛔ 손님이 가격 바꾸기 · 재고 크게 바꾸기 · 상태 거짓말', async () => {
    await assertFails(updateDoc(doc(db(BUYER), 'products', 'p1'), { discountPrice: 0 }));
    await assertFails(reserveTx(BUYER, 'r2', reservation({ quantity: 1 }), 2, 'SOLD_OUT'));
    await assertFails(reserveTx(BUYER, 'r3', reservation({ quantity: 1 }), 2, 'ENDED'));
  });
  test('✅ 판매 끝난 상품을 손님이 취소하면 재고만 돌려놓기', async () => {
    await seed((f) => updateDoc(doc(f, 'products', 'p1'), { status: 'ENDED', stockQuantity: 1 }));
    await assertFails(cancelTx(BUYER, 'r1', 2, 'ON_SALE'));
    await assertSucceeds(cancelTx(BUYER, 'r1', 2, 'ENDED'));
  });
});

// ───────── 예약 ─────────
describe('예약 만들기', () => {
  test('✅ 앱처럼 트랜잭션으로 예약 + 재고 차감', async () => {
    await assertSucceeds(reserveTx(BUYER, 'r2', reservation()));
  });
  test('⛔ 재고를 줄이지 않고 예약만 만들기', async () => {
    await assertFails(setDoc(doc(db(BUYER), 'reservations', 'r2'), reservation()));
  });
  test('⛔ 판매 끝난·품절 상품 예약 · 남은 수량보다 많이 예약', async () => {
    await seed((f) => updateDoc(doc(f, 'products', 'p1'), { saleEndAt: hoursFromNow(-1) }));
    await assertFails(reserveTx(BUYER, 'r2', reservation()));
    await seed((f) => updateDoc(doc(f, 'products', 'p1'), { saleEndAt: hoursFromNow(2), status: 'SOLD_OUT', stockQuantity: 0 }));
    await assertFails(reserveTx(BUYER, 'r3', reservation(), 0, 'SOLD_OUT'));
    await seed((f) => updateDoc(doc(f, 'products', 'p1'), { status: 'ON_SALE', stockQuantity: 3 }));
    await assertFails(reserveTx(BUYER, 'r4', reservation({ quantity: 4 }), -1, 'SOLD_OUT'));
  });
  test('⛔ 가격을 싸게 바꿔서 예약 · 남의 이름으로 예약', async () => {
    await assertFails(reserveTx(BUYER, 'r3', reservation({ unitDiscountPrice: 10 })));
    await assertFails(reserveTx(BUYER, 'r4', reservation({ userId: OTHER_BUYER })));
  });
  test('⛔ 사장님을 다른 사람으로 적기 · 처음부터 수령 완료로 만들기', async () => {
    await assertFails(reserveTx(BUYER, 'r5', reservation({ storeOwnerId: OTHER_SELLER })));
    await assertFails(reserveTx(BUYER, 'r6', reservation({ status: 'PICKED_UP' })));
  });
});

describe('예약 상태 바꾸기', () => {
  test('✅ 손님: 마감 30분 전 알림 표시 · 취소', async () => {
    await assertSucceeds(updateDoc(doc(db(BUYER), 'reservations', 'r1'), { pickupReminded: true }));
    await assertSucceeds(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), {
        status: 'CANCELLED', cancelReason: 'CUSTOMER_SIMPLE', cancelledAt: Timestamp.now(),
      }),
    );
  });
  test('⛔ 손님이 스스로 수령 완료 처리 · 판매자 사정으로 취소(전액 환불) 꾸미기', async () => {
    await assertFails(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), { status: 'PICKED_UP', pickedUpAt: Timestamp.now() }),
    );
    await assertFails(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), { status: 'CANCELLED', cancelReason: 'SELLER' }),
    );
  });
  test('⛔ 손님이 수량·가격 바꾸기', async () => {
    await assertFails(updateDoc(doc(db(BUYER), 'reservations', 'r1'), { quantity: 5 }));
    await assertFails(updateDoc(doc(db(BUYER), 'reservations', 'r1'), { unitDiscountPrice: 1 }));
  });
  test('⛔ 마감 전에 노쇼로 만들기 · ✅ 마감 뒤 노쇼', async () => {
    await assertFails(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), { status: 'EXPIRED', cancelReason: 'NO_SHOW' }),
    );
    await seed((f) =>
      updateDoc(doc(f, 'reservations', 'r1'), { 'product.saleEndAt': hoursFromNow(-1) }),
    );
    await assertSucceeds(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), {
        status: 'EXPIRED', cancelReason: 'NO_SHOW', expiredAt: Timestamp.now(),
      }),
    );
  });
  test('✅ 사장님: 수령 확인 · 판매자 사정 취소', async () => {
    await assertSucceeds(
      updateDoc(doc(db(SELLER), 'reservations', 'r1'), { status: 'PICKED_UP', pickedUpAt: Timestamp.now() }),
    );
    await seed((f) => setDoc(doc(f, 'reservations', 'r7'), reservation()));
    await assertSucceeds(
      updateDoc(doc(db(SELLER), 'reservations', 'r7'), { status: 'CANCELLED', cancelReason: 'SELLER' }),
    );
  });
  test('⛔ 끝난 예약 되살리기 · 다른 사장님이 고치기 · 남의 예약 보기', async () => {
    await seed((f) => updateDoc(doc(f, 'reservations', 'r1'), { status: 'CANCELLED' }));
    await assertFails(updateDoc(doc(db(BUYER), 'reservations', 'r1'), { status: 'RESERVED' }));
    await assertFails(updateDoc(doc(db(OTHER_SELLER), 'reservations', 'r1'), { status: 'PICKED_UP' }));
    await assertFails(getDoc(doc(db(OTHER_BUYER), 'reservations', 'r1')));
  });
});

// ───────── 알림 ─────────
describe('알림', () => {
  const note = (over = {}) => ({
    userId: BUYER, type: 'RESERVED', title: 't', message: 'm', referenceId: null, isRead: false, ...over,
  });
  test('✅ 나에게 · 같은 예약의 손님↔사장님끼리 보내기', async () => {
    await assertSucceeds(setDoc(doc(db(BUYER), 'notifications', 'n1'), note()));
    await assertSucceeds(
      setDoc(doc(db(BUYER), 'notifications', 'n2'), note({ userId: SELLER, type: 'NEW_RESERVATION', referenceId: 'r1' })),
    );
    await assertSucceeds(
      setDoc(doc(db(SELLER), 'notifications', 'n3'), note({ userId: BUYER, type: 'PICKED_UP', referenceId: 'r1' })),
    );
  });
  test('✅ 내 매장을 찜한 손님에게 새 상품 추천', async () => {
    await seed((f) => setDoc(doc(f, 'favorites', `${BUYER}_store-seller1`), { userId: BUYER, storeId: 'store-seller1' }));
    await assertSucceeds(
      setDoc(doc(db(SELLER), 'notifications', 'n4'), note({ type: 'RECOMMENDATION', referenceId: 'p1' })),
    );
  });
  test('⛔ 아무에게나 알림 보내기(스팸) · 찜 안 한 사람에게 추천', async () => {
    await assertFails(setDoc(doc(db(OTHER_BUYER), 'notifications', 'n5'), note()));
    await assertFails(
      setDoc(doc(db(OTHER_SELLER), 'notifications', 'n6'), note({ type: 'NEW_RESERVATION', referenceId: 'r1' })),
    );
    await assertFails(
      setDoc(doc(db(SELLER), 'notifications', 'n7'), note({ userId: OTHER_BUYER, type: 'RECOMMENDATION', referenceId: 'p1' })),
    );
  });
  test('✅ 받은 사람이 읽음 처리 · ⛔ 내용 고치기', async () => {
    await seed((f) => setDoc(doc(f, 'notifications', 'n8'), note()));
    await assertSucceeds(updateDoc(doc(db(BUYER), 'notifications', 'n8'), { isRead: true, readAt: Timestamp.now() }));
    await assertFails(updateDoc(doc(db(BUYER), 'notifications', 'n8'), { title: '가짜' }));
  });
});

// ───────── 찜·행동 기록·설정 ─────────
describe('찜 · 행동 기록 · 설정', () => {
  test('✅ 내 찜 · ⛔ 남의 이름으로 찜', async () => {
    await assertSucceeds(setDoc(doc(db(BUYER), 'favorites', `${BUYER}_s1`), { userId: BUYER, storeId: 's1' }));
    await assertFails(setDoc(doc(db(BUYER), 'favorites', `${OTHER_BUYER}_s1`), { userId: OTHER_BUYER, storeId: 's1' }));
  });
  test('✅ 내 행동 기록 · ⛔ 남의 기록 · 기록 지우기', async () => {
    await assertSucceeds(setDoc(doc(db(BUYER), 'user_behavior_events', 'e1'), { userId: BUYER, eventType: 'VIEW_PRODUCT' }));
    await assertFails(setDoc(doc(db(BUYER), 'user_behavior_events', 'e2'), { userId: OTHER_BUYER }));
    await assertFails(deleteDoc(doc(db(BUYER), 'user_behavior_events', 'e1')));
  });
  test('✅ 추천 설정 읽기 · ⛔ 앱에서 바꾸기', async () => {
    await assertSucceeds(getDoc(doc(db(null), 'app_config', 'ai_recommendation_weights')));
    await assertFails(setDoc(doc(db(SELLER), 'app_config', 'ai_recommendation_weights'), { weights: {} }));
  });
});

// ───────── 결제 방법 ─────────
const card = (over = {}) =>
  reservation({
    paymentMethod: 'CARD',
    paymentStatus: 'PAID',
    cardLabel: '신한카드 ··1234',
    paidAt: Timestamp.now(),
    refundedAt: null,
    ...over,
  });
const onSite = (over = {}) =>
  reservation({ paymentMethod: 'ON_SITE', paymentStatus: 'UNPAID', cardLabel: null, paidAt: null, refundedAt: null, ...over });

describe('결제 방법 (매장 결제 · 카드 미리 결제)', () => {
  test('✅ 매장 결제 예약 · 카드 결제 예약 만들기', async () => {
    await assertSucceeds(reserveTx(BUYER, 'pay1', onSite()));
    await assertSucceeds(reserveTx(BUYER, 'pay2', card(), 1));
  });
  test('⛔ 매장 결제인데 결제 완료로 만들기 · 카드 결제인데 결제 전 · 처음부터 환불 완료', async () => {
    await assertFails(reserveTx(BUYER, 'pay3', onSite({ paymentStatus: 'PAID' })));
    await assertFails(reserveTx(BUYER, 'pay4', card({ paymentStatus: 'UNPAID' })));
    await assertFails(reserveTx(BUYER, 'pay5', card({ paymentStatus: 'REFUNDED' })));
    await assertFails(reserveTx(BUYER, 'pay6', card({ cardLabel: null })));
  });
  test('✅ 카드 결제 · 상품 하자로 취소하면 환불 / ⛔ 단순 변심인데 환불', async () => {
    await seed(async (f) => {
      await setDoc(doc(f, 'reservations', 'c1'), card());
      await setDoc(doc(f, 'reservations', 'c2'), card());
    });
    await assertSucceeds(
      updateDoc(doc(db(BUYER), 'reservations', 'c1'), {
        status: 'CANCELLED', cancelReason: 'PRODUCT_ISSUE', cancelledAt: Timestamp.now(),
        paymentStatus: 'REFUNDED', refundedAt: Timestamp.now(),
      }),
    );
    await assertFails(
      updateDoc(doc(db(BUYER), 'reservations', 'c2'), {
        status: 'CANCELLED', cancelReason: 'CUSTOMER_SIMPLE', cancelledAt: Timestamp.now(),
        paymentStatus: 'REFUNDED', refundedAt: Timestamp.now(),
      }),
    );
    // 단순 변심 취소는 결제 그대로면 됨
    await assertSucceeds(
      updateDoc(doc(db(BUYER), 'reservations', 'c2'), {
        status: 'CANCELLED', cancelReason: 'CUSTOMER_SIMPLE', cancelledAt: Timestamp.now(),
      }),
    );
  });
  test('✅ 사장님: 매장 결제 받고 수령 확인 · 카드 결제 판매자 취소 환불', async () => {
    await seed(async (f) => {
      await setDoc(doc(f, 'reservations', 'o1'), onSite());
      await setDoc(doc(f, 'reservations', 'c3'), card());
    });
    await assertSucceeds(
      updateDoc(doc(db(SELLER), 'reservations', 'o1'), {
        status: 'PICKED_UP', pickedUpAt: Timestamp.now(), paymentStatus: 'PAID', paidAt: Timestamp.now(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db(SELLER), 'reservations', 'c3'), {
        status: 'CANCELLED', cancelReason: 'SELLER', cancelledAt: Timestamp.now(),
        paymentStatus: 'REFUNDED', refundedAt: Timestamp.now(),
      }),
    );
  });
  test('⛔ 손님이 매장 결제를 결제 완료로 · 예약 중 결제 상태 바꾸기 · 매장 결제를 환불', async () => {
    await seed(async (f) => {
      await setDoc(doc(f, 'reservations', 'o2'), onSite());
    });
    await assertFails(
      updateDoc(doc(db(BUYER), 'reservations', 'o2'), { paymentStatus: 'PAID', paidAt: Timestamp.now() }),
    );
    await assertFails(
      updateDoc(doc(db(SELLER), 'reservations', 'o2'), {
        status: 'CANCELLED', cancelReason: 'SELLER', paymentStatus: 'REFUNDED', refundedAt: Timestamp.now(),
      }),
    );
  });
  test('✅ 결제 칸이 없던 예전 예약도 앱이 기본값을 채워 취소 가능', async () => {
    await assertSucceeds(
      updateDoc(doc(db(BUYER), 'reservations', 'r1'), {
        status: 'CANCELLED', cancelReason: 'CUSTOMER_SIMPLE', cancelledAt: Timestamp.now(),
        paymentStatus: 'UNPAID', paidAt: null, refundedAt: null,
      }),
    );
  });
  test('✅ 카드 5개까지 등록 · ⛔ 6개', async () => {
    const cards = (n) => Array.from({ length: n }, (_, i) => ({ id: `c${i}`, company: '신한카드', last4: '1234' }));
    await assertSucceeds(updateDoc(doc(db(BUYER), 'users', BUYER), { paymentCards: cards(5) }));
    await assertFails(updateDoc(doc(db(BUYER), 'users', BUYER), { paymentCards: cards(6) }));
  });
});

// ───────── 후기 ─────────
const review = (over = {}) => ({
  userId: BUYER,
  nickname: '손님',
  storeId: 'store-seller1',
  productId: 'p1',
  productName: '버터 크루아상',
  rating: 5,
  content: '맛있어요',
  ...over,
});

describe('후기', () => {
  beforeEach(async () => {
    await seed(async (f) => {
      await setDoc(doc(f, 'reservations', 'done1'), reservation({ status: 'PICKED_UP' }));
      await setDoc(doc(f, 'reservations', 'done2'), reservation({ userId: OTHER_BUYER, status: 'PICKED_UP' }));
    });
  });
  test('✅ 받아 간 내 예약에 후기 · 로그인 없이 후기 보기', async () => {
    await assertSucceeds(setDoc(doc(db(BUYER), 'reviews', 'done1'), review()));
    await assertSucceeds(getDoc(doc(db(null), 'reviews', 'done1')));
  });
  test('⛔ 아직 안 받은 예약 · 남의 예약 · 없는 예약에 후기', async () => {
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'r1'), review()));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done2'), review()));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'nope'), review()));
  });
  test('⛔ 별점 0·6·소수 · 300자 넘는 내용 · 다른 매장으로 적기', async () => {
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done1'), review({ rating: 0 })));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done1'), review({ rating: 6 })));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done1'), review({ rating: 4.5 })));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done1'), review({ content: 'a'.repeat(301) })));
    await assertFails(setDoc(doc(db(BUYER), 'reviews', 'done1'), review({ storeId: 's1' })));
  });
  test('✅ 내 후기 고치기·지우기 · ⛔ 남이 고치기·지우기 · 매장 바꾸기', async () => {
    await seed((f) => setDoc(doc(f, 'reviews', 'done1'), review()));
    await assertSucceeds(updateDoc(doc(db(BUYER), 'reviews', 'done1'), { rating: 4, content: '괜찮아요' }));
    await assertFails(updateDoc(doc(db(BUYER), 'reviews', 'done1'), { storeId: 's1' }));
    await assertFails(updateDoc(doc(db(SELLER), 'reviews', 'done1'), { rating: 1 }));
    await assertFails(deleteDoc(doc(db(SELLER), 'reviews', 'done1')));
    await assertSucceeds(deleteDoc(doc(db(BUYER), 'reviews', 'done1')));
  });
});
