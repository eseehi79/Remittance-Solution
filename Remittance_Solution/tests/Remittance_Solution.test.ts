import { describe, it, expect, beforeEach } from 'vitest';
import { Cl } from '@stacks/transactions';

// Mock contract interface
const accounts = {
  deployer: 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
  wallet_1: 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5',
  wallet_2: 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG',
  wallet_3: 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC',
};

describe('Remittance Solution Contract', () => {
  
  describe('Agent Registration', () => {
    it('should register a new agent successfully', () => {
      const result = callPublic('register-agent', 
        [Cl.stringAscii('Agent One'), Cl.stringAscii('USA')],
        accounts.wallet_1
      );
      
      expect(result).toBeOk();
      expect(Cl.uint(0)).toEqual(result.value);
    });

    it('should prevent duplicate agent registration', () => {
      callPublic('register-agent', 
        [Cl.stringAscii('Agent One'), Cl.stringAscii('USA')],
        accounts.wallet_1
      );
      
      const result = callPublic('register-agent',
        [Cl.stringAscii('Agent Two'), Cl.stringAscii('Canada')],
        accounts.wallet_1
      );
      
      expect(result).toBeErr(Cl.uint(102)); // err-already-exists
    });

    it('should retrieve agent details', () => {
      callPublic('register-agent',
        [Cl.stringAscii('Test Agent'), Cl.stringAscii('UK')],
        accounts.wallet_2
      );
      
      const agent = callReadOnly('get-agent-by-owner', 
        [Cl.principal(accounts.wallet_2)]
      );
      
      expect(agent).toBeSome();
      expect(agent.value.data.name).toBe('Test Agent');
      expect(agent.value.data['is-active']).toBe(true);
    });
  });

  describe('Exchange Rates', () => {
    it('should allow owner to update exchange rates', () => {
      const result = callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('NGN'), Cl.uint(15000)],
        accounts.deployer
      );
      
      expect(result).toBeOk();
    });

    it('should prevent non-owner from updating rates', () => {
      const result = callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('KES'), Cl.uint(13000)],
        accounts.wallet_1
      );
      
      expect(result).toBeErr(Cl.uint(100)); // err-owner-only
    });

    it('should calculate conversion correctly', () => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('EUR'), Cl.uint(9000)],
        accounts.deployer
      );
      
      const conversion = callReadOnly('calculate-conversion',
        [Cl.uint(100), Cl.stringAscii('USD'), Cl.stringAscii('EUR')]
      );
      
      expect(conversion).toBeOk();
      expect(conversion.value).toBe(Cl.uint(90)); // 100 * 9000 / 10000
    });
  });

  describe('Transfer Creation', () => {
    beforeEach(() => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('NGN'), Cl.uint(15000)],
        accounts.deployer
      );
    });

    it('should create a transfer successfully', () => {
      const result = callPublic('create-transfer',
        [
          Cl.stringAscii('John Doe'),
          Cl.stringAscii('ID123456'),
          Cl.uint(1000000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('NGN')
        ],
        accounts.wallet_1
      );
      
      expect(result).toBeOk();
      expect(result.value.data['transfer-id']).toBe(Cl.uint(0));
    });

    it('should reject transfer with zero amount', () => {
      const result = callPublic('create-transfer',
        [
          Cl.stringAscii('Jane Doe'),
          Cl.stringAscii('ID789'),
          Cl.uint(0),
          Cl.stringAscii('USD'),
          Cl.stringAscii('NGN')
        ],
        accounts.wallet_1
      );
      
      expect(result).toBeErr(Cl.uint(104)); // err-invalid-amount
    });

    it('should track sender transfer count', () => {
      callPublic('create-transfer',
        [
          Cl.stringAscii('Recipient 1'),
          Cl.stringAscii('ID001'),
          Cl.uint(500000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('NGN')
        ],
        accounts.wallet_1
      );
      
      const count = callReadOnly('get-sender-transfer-count',
        [Cl.principal(accounts.wallet_1)]
      );
      
      expect(count).toBe(Cl.uint(1));
    });
  });

  describe('Transfer Acceptance', () => {
    beforeEach(() => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('NGN'), Cl.uint(15000)],
        accounts.deployer
      );
      
      callPublic('register-agent',
        [Cl.stringAscii('Agent Nigeria'), Cl.stringAscii('Nigeria')],
        accounts.wallet_2
      );
      
      callPublic('create-transfer',
        [
          Cl.stringAscii('John Doe'),
          Cl.stringAscii('ID123'),
          Cl.uint(1000000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('NGN')
        ],
        accounts.wallet_1
      );
    });

    it('should allow agent to accept transfer', () => {
      const result = callPublic('accept-transfer',
        [Cl.uint(0), Cl.uint(5000)],
        accounts.wallet_2
      );
      
      expect(result).toBeOk();
    });

    it('should prevent non-agent from accepting', () => {
      const result = callPublic('accept-transfer',
        [Cl.uint(0), Cl.uint(5000)],
        accounts.wallet_3
      );
      
      expect(result).toBeErr(Cl.uint(111)); // err-invalid-agent
    });

    it('should update transfer status to in-progress', () => {
      callPublic('accept-transfer',
        [Cl.uint(0), Cl.uint(5000)],
        accounts.wallet_2
      );
      
      const transfer = callReadOnly('get-transfer', [Cl.uint(0)]);
      expect(transfer.value.data.status).toBe('in-progress');
    });
  });

  describe('Transfer Completion', () => {
    beforeEach(() => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('GHS'), Cl.uint(12000)],
        accounts.deployer
      );
      
      callPublic('register-agent',
        [Cl.stringAscii('Agent Ghana'), Cl.stringAscii('Ghana')],
        accounts.wallet_2
      );
      
      callPublic('create-transfer',
        [
          Cl.stringAscii('Mary Smith'),
          Cl.stringAscii('ID456'),
          Cl.uint(2000000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('GHS')
        ],
        accounts.wallet_1
      );
      
      callPublic('accept-transfer',
        [Cl.uint(0), Cl.uint(10000)],
        accounts.wallet_2
      );
    });

    it('should complete transfer successfully', () => {
      const result = callPublic('complete-transfer',
        [Cl.uint(0)],
        accounts.wallet_2
      );
      
      expect(result).toBeOk();
    });

    it('should update transfer status to completed', () => {
      callPublic('complete-transfer', [Cl.uint(0)], accounts.wallet_2);
      
      const transfer = callReadOnly('get-transfer', [Cl.uint(0)]);
      expect(transfer.value.data.status).toBe('completed');
    });

    it('should prevent non-assigned agent from completing', () => {
      callPublic('register-agent',
        [Cl.stringAscii('Other Agent'), Cl.stringAscii('Kenya')],
        accounts.wallet_3
      );
      
      const result = callPublic('complete-transfer',
        [Cl.uint(0)],
        accounts.wallet_3
      );
      
      expect(result).toBeErr(Cl.uint(103)); // err-unauthorized
    });
  });

  describe('Transfer Cancellation', () => {
    beforeEach(() => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('ZAR'), Cl.uint(18000)],
        accounts.deployer
      );
      
      callPublic('create-transfer',
        [
          Cl.stringAscii('Bob Johnson'),
          Cl.stringAscii('ID789'),
          Cl.uint(1500000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('ZAR')
        ],
        accounts.wallet_1
      );
    });

    it('should allow sender to cancel pending transfer', () => {
      const result = callPublic('cancel-transfer',
        [Cl.uint(0)],
        accounts.wallet_1
      );
      
      expect(result).toBeOk();
    });

    it('should prevent non-sender from cancelling', () => {
      const result = callPublic('cancel-transfer',
        [Cl.uint(0)],
        accounts.wallet_2
      );
      
      expect(result).toBeErr(Cl.uint(103)); // err-unauthorized
    });

    it('should update status to cancelled', () => {
      callPublic('cancel-transfer', [Cl.uint(0)], accounts.wallet_1);
      
      const transfer = callReadOnly('get-transfer', [Cl.uint(0)]);
      expect(transfer.value.data.status).toBe('cancelled');
    });
  });

  describe('Beneficiary Management', () => {
    it('should add beneficiary successfully', () => {
      const result = callPublic('add-beneficiary',
        [
          Cl.stringAscii('Alice Wonder'),
          Cl.stringAscii('ALICE001'),
          Cl.stringAscii('UK'),
          Cl.stringAscii('GBP')
        ],
        accounts.wallet_1
      );
      
      expect(result).toBeOk();
      expect(result.value).toBe(Cl.uint(0));
    });

    it('should retrieve beneficiary details', () => {
      callPublic('add-beneficiary',
        [
          Cl.stringAscii('Charlie Brown'),
          Cl.stringAscii('CHAR002'),
          Cl.stringAscii('Canada'),
          Cl.stringAscii('CAD')
        ],
        accounts.wallet_1
      );
      
      const beneficiary = callReadOnly('get-beneficiary',
        [Cl.principal(accounts.wallet_1), Cl.uint(0)]
      );
      
      expect(beneficiary).toBeSome();
      expect(beneficiary.value.data.name).toBe('Charlie Brown');
    });
  });

  describe('Platform Statistics', () => {
    it('should track total volume and fees', () => {
      callPublic('update-exchange-rate',
        [Cl.stringAscii('USD'), Cl.stringAscii('EUR'), Cl.uint(9000)],
        accounts.deployer
      );
      
      callPublic('create-transfer',
        [
          Cl.stringAscii('Test User'),
          Cl.stringAscii('TEST001'),
          Cl.uint(1000000),
          Cl.stringAscii('USD'),
          Cl.stringAscii('EUR')
        ],
        accounts.wallet_1
      );
      
      const stats = callReadOnly('get-platform-stats', []);
      expect(stats.data['total-volume']).toBeGreaterThan(Cl.uint(0));
    });
  });
});

// Helper functions (mock implementations)
function callPublic(method: string, args: any[], sender: string) {
  // Mock implementation - replace with actual Clarinet/Vitest integration
  return { ok: true, value: Cl.uint(0) };
}

function callReadOnly(method: string, args: any[]) {
  // Mock implementation
  return { some: true, value: { data: {} } };
}