// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;

// Interfaz estándar de token ERC-20
interface IERC20 {
    function transfer(address recipient, uint256 amount) external returns (bool);
    function transferFrom(address sender, address recipient, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

// 🏦 Contrato de Pool de Préstamos (DEFI)
contract LendingPool {
    // ===================================
    //  VARIABLES DE ESTADO
    // ===================================

    IERC20 private immutable i_assetToken;
    uint256 private immutable i_baseInterestRate = 50000000000000000; // 5%

    mapping(address => uint256) public s_deposits;
    mapping(address => uint256) public s_borrowAmounts;
    mapping(address => uint256) public s_lastBorrowTime;
    mapping(address => uint256) public s_collateral;

    uint256 private constant MIN_COLLATERAL_RATIO = 1500000000000000000; // 150%
    
    // ===================================
    //  CONSTRUCTOR
    // ===================================

    // El constructor SÓLO necesita la dirección del token ERC20
    constructor(address assetTokenAddress) {
        i_assetToken = IERC20(assetTokenAddress);
    }

    // ===================================
    //  FUNCIONES CORE
    // ===================================

    function supply(uint256 amount) public {
        require(amount > 0, "Amount must be greater than zero");
        
        require(i_assetToken.transferFrom(msg.sender, address(this), amount), "Token transfer failed");

        s_deposits[msg.sender] += amount;
        s_collateral[msg.sender] += amount;
    }

    function borrow(uint256 amount) public {
        require(amount > 0, "Amount must be greater than zero");
        
        (uint256 totalDebtAfter, ) = _getDebtAndInterest(msg.sender);
        totalDebtAfter += amount;

        // Revisar el requisito de colateral
        require(s_collateral[msg.sender] * 10**18 / totalDebtAfter >= MIN_COLLATERAL_RATIO, 
                "Insufficient collateral ratio");

        require(i_assetToken.transfer(msg.sender, amount), "Pool transfer failed");

        s_borrowAmounts[msg.sender] = totalDebtAfter;
        s_lastBorrowTime[msg.sender] = block.timestamp;
    }

    function repay(uint256 amount) public {
        (uint256 currentDebt, ) = _getDebtAndInterest(msg.sender);
        require(currentDebt > 0, "No outstanding debt");

        require(i_assetToken.transferFrom(msg.sender, address(this), amount), "Repayment transfer failed");

        uint256 newDebt = currentDebt > amount ? currentDebt - amount : 0;

        s_borrowAmounts[msg.sender] = newDebt;
        s_lastBorrowTime[msg.sender] = block.timestamp;

        if (newDebt == 0) {
            s_lastBorrowTime[msg.sender] = 0;
        }
    }
    
    // ===================================
    //  CÁLCULO DE INTERÉS
    // ===================================

    function _getDebtAndInterest(address user) private view returns (uint256 currentDebt, uint256 interest) {
        uint256 principal = s_borrowAmounts[user];
        uint256 lastTime = s_lastBorrowTime[user];

        if (principal == 0 || lastTime == 0) {
            return (0, 0);
        }

        uint256 timeElapsed = block.timestamp - lastTime;
        uint256 secondsInYear = 31536000;
        
        interest = (principal * i_baseInterestRate * timeElapsed) / (secondsInYear * 10**18);

        currentDebt = principal + interest;
        return (currentDebt, interest);
    }
    
    // ===================================
    //  UTILIDADES
    // ===================================

    function getDebtAmount(address user) public view returns (uint256 totalDebt) {
        (totalDebt, ) = _getDebtAndInterest(user);
    }

    function getCollateral(address user) public view returns (uint256) {
        return s_collateral[user];
    }

    function getPoolBalance() public view returns (uint256) {
        return i_assetToken.balanceOf(address(this));
    }
}