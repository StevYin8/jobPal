import { describe, it, expect } from '@ohos/hypium';
import { JWTUtil } from '../../../main/ets/utils/JWTUtil';

interface DemoPayload {
  sub: string;
  name: string;
  iat: number;
}

export default function JWTUtilTest() {
  describe('JWTUtil Unit Test', () => {
    it('decodeJwtObj should decode payload string', 0, () => {
      const token = 'eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.eyJzdWIiOiIxMjMiLCJuYW1lIjoiU3RldiIsImlhdCI6MTUxNjIzOTAyMn0.';
      const decoded = JWTUtil.decodeJwtObj(token);
      expect(decoded).assertEqual('{"sub":"123","name":"Stev","iat":1516239022}');
    });

    it('decodeJwtPayload should parse payload object', 0, () => {
      const token = 'eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.eyJzdWIiOiIxMjMiLCJuYW1lIjoiU3RldiIsImlhdCI6MTUxNjIzOTAyMn0.';
      const payload = JWTUtil.decodeJwtPayload<DemoPayload>(token);
      expect(payload !== null).assertTrue();
      expect(payload?.sub).assertEqual('123');
      expect(payload?.name).assertEqual('Stev');
    });

    it('invalid jwt should return empty/null', 0, () => {
      const invalid = 'invalid-jwt';
      expect(JWTUtil.decodeJwtObj(invalid)).assertEqual('');
      expect(JWTUtil.decodeJwtPayload<DemoPayload>(invalid) === null).assertTrue();
    });
  });
}
