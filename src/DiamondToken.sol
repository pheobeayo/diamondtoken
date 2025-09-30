// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IDiamondCut {
    enum FacetCutAction {Add, Replace, Remove}
    struct FacetCut {
        address facetAddress;
        FacetCutAction action;
        bytes4[] functionSelectors;
    }

    function diamondCut(
        FacetCut[] calldata _diamondCut,
        address _init,
        bytes calldata _calldata
    ) external;

    event DiamondCut(FacetCut[] _diamondCut, address _init, bytes _calldata);
}

library LibDiamond {
    bytes32 constant DIAMOND_STORAGE_POSITION = keccak256("diamond.standard.diamond.storage");

    struct FacetAddressAndPosition {
        address facetAddress;
        uint96 functionSelectorPosition;
    }

    struct FacetFunctionSelectors {
        bytes4[] functionSelectors;
        uint256 facetAddressPosition;
    }

    struct DiamondStorage {
        mapping(bytes4 => FacetAddressAndPosition) selectorToFacetAndPosition;
        mapping(address => FacetFunctionSelectors) facetFunctionSelectors;
        address[] facetAddresses;
        mapping(bytes4 => bool) supportedInterfaces;
    }

    function diamondStorage() internal pure returns (DiamondStorage storage ds) {
        bytes32 position = DIAMOND_STORAGE_POSITION;
        assembly {
            ds.slot := position
        }
    }

    event DiamondCut(IDiamondCut.FacetCut[] _diamondCut, address _init, bytes _calldata);

    function diamondCut(
        IDiamondCut.FacetCut[] memory _diamondCut,
        address _init,
        bytes memory _calldata
    ) internal {
        for (uint256 facetIndex; facetIndex < _diamondCut.length; facetIndex++) {
            IDiamondCut.FacetCutAction action = _diamondCut[facetIndex].action;
            if (action == IDiamondCut.FacetCutAction.Add) {
                addFunctions(_diamondCut[facetIndex].facetAddress, _diamondCut[facetIndex].functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Replace) {
                replaceFunctions(_diamondCut[facetIndex].facetAddress, _diamondCut[facetIndex].functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Remove) {
                removeFunctions(_diamondCut[facetIndex].facetAddress, _diamondCut[facetIndex].functionSelectors);
            } else {
                revert("LibDiamondCut: Incorrect FacetCutAction");
            }
        }
        emit DiamondCut(_diamondCut, _init, _calldata);
        initializeDiamondCut(_init, _calldata);
    }

    function addFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_functionSelectors.length > 0, "LibDiamondCut: No selectors in facet to cut");
        DiamondStorage storage ds = diamondStorage();
        require(_facetAddress != address(0), "LibDiamondCut: Add facet can't be address(0)");
        uint96 selectorPosition = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);
        if (selectorPosition == 0) {
            addFacet(ds, _facetAddress);
        }
        for (uint256 selectorIndex; selectorIndex < _functionSelectors.length; selectorIndex++) {
            bytes4 selector = _functionSelectors[selectorIndex];
            address oldFacetAddress = ds.selectorToFacetAndPosition[selector].facetAddress;
            require(oldFacetAddress == address(0), "LibDiamondCut: Can't add function that already exists");
            addFunction(ds, selector, selectorPosition, _facetAddress);
            selectorPosition++;
        }
    }

    function replaceFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_functionSelectors.length > 0, "LibDiamondCut: No selectors in facet to cut");
        DiamondStorage storage ds = diamondStorage();
        require(_facetAddress != address(0), "LibDiamondCut: Add facet can't be address(0)");
        uint96 selectorPosition = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);
        if (selectorPosition == 0) {
            addFacet(ds, _facetAddress);
        }
        for (uint256 selectorIndex; selectorIndex < _functionSelectors.length; selectorIndex++) {
            bytes4 selector = _functionSelectors[selectorIndex];
            address oldFacetAddress = ds.selectorToFacetAndPosition[selector].facetAddress;
            require(oldFacetAddress != _facetAddress, "LibDiamondCut: Can't replace function with same function");
            removeFunction(ds, oldFacetAddress, selector);
            addFunction(ds, selector, selectorPosition, _facetAddress);
            selectorPosition++;
        }
    }

    function removeFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_functionSelectors.length > 0, "LibDiamondCut: No selectors in facet to cut");
        DiamondStorage storage ds = diamondStorage();
        require(_facetAddress == address(0), "LibDiamondCut: Remove facet address must be address(0)");
        for (uint256 selectorIndex; selectorIndex < _functionSelectors.length; selectorIndex++) {
            bytes4 selector = _functionSelectors[selectorIndex];
            address oldFacetAddress = ds.selectorToFacetAndPosition[selector].facetAddress;
            removeFunction(ds, oldFacetAddress, selector);
        }
    }

    function addFacet(DiamondStorage storage ds, address _facetAddress) internal {
        enforceHasContractCode(_facetAddress, "LibDiamondCut: New facet has no code");
        ds.facetFunctionSelectors[_facetAddress].facetAddressPosition = ds.facetAddresses.length;
        ds.facetAddresses.push(_facetAddress);
        ds.facetFunctionSelectors[_facetAddress].functionSelectors = new bytes4[](0);
    }

    function addFunction(DiamondStorage storage ds, bytes4 _selector, uint96 _selectorPosition, address _facetAddress) internal {
        ds.selectorToFacetAndPosition[_selector].functionSelectorPosition = _selectorPosition;
        ds.facetFunctionSelectors[_facetAddress].functionSelectors.push(_selector);
        ds.selectorToFacetAndPosition[_selector].facetAddress = _facetAddress;
    }

    function removeFunction(DiamondStorage storage ds, address _facetAddress, bytes4 _selector) internal {
        require(_facetAddress != address(0), "LibDiamondCut: Can't remove function that doesn't exist");
        require(_facetAddress != address(this), "LibDiamondCut: Can't remove immutable function");
        uint256 selectorPosition = ds.selectorToFacetAndPosition[_selector].functionSelectorPosition;
        uint256 lastSelectorPosition = ds.facetFunctionSelectors[_facetAddress].functionSelectors.length - 1;
        if (selectorPosition != lastSelectorPosition) {
            bytes4 lastSelector = ds.facetFunctionSelectors[_facetAddress].functionSelectors[lastSelectorPosition];
            ds.facetFunctionSelectors[_facetAddress].functionSelectors[selectorPosition] = lastSelector;
            ds.selectorToFacetAndPosition[lastSelector].functionSelectorPosition = uint96(selectorPosition);
        }
        ds.facetFunctionSelectors[_facetAddress].functionSelectors.pop();
        delete ds.selectorToFacetAndPosition[_selector];
        if (lastSelectorPosition == 0) {
            uint256 lastFacetAddressPosition = ds.facetAddresses.length - 1;
            uint256 facetAddressPosition = ds.facetFunctionSelectors[_facetAddress].facetAddressPosition;
            if (facetAddressPosition != lastFacetAddressPosition) {
                address lastFacetAddress = ds.facetAddresses[lastFacetAddressPosition];
                ds.facetAddresses[facetAddressPosition] = lastFacetAddress;
                ds.facetFunctionSelectors[lastFacetAddress].facetAddressPosition = facetAddressPosition;
            }
            ds.facetAddresses.pop();
            delete ds.facetFunctionSelectors[_facetAddress].facetAddressPosition;
        }
    }

    function initializeDiamondCut(address _init, bytes memory _calldata) internal {
        if (_init == address(0)) {
            require(_calldata.length == 0, "LibDiamondCut: _init is address(0) but_calldata is not empty");
        } else {
            require(_calldata.length > 0, "LibDiamondCut: _calldata is empty but _init is not address(0)");
            if (_init != address(this)) {
                enforceHasContractCode(_init, "LibDiamondCut: _init address has no code");
            }
            (bool success, bytes memory error) = _init.delegatecall(_calldata);
            if (!success) {
                if (error.length > 0) {
                    revert(string(error));
                } else {
                    revert("LibDiamondCut: _init function reverted");
                }
            }
        }
    }

    function enforceHasContractCode(address _contract, string memory _errorMessage) internal view {
        uint256 contractSize;
        assembly {
            contractSize := extcodesize(_contract)
        }
        require(contractSize > 0, _errorMessage);
    }
}

contract Diamond is Ownable {
    constructor(
        address _contractOwner,
        address _diamondCutFacet,
        address _diamondLoupeFacet,
        address _erc20Facet,
        address _adminFacet,
        string memory _name,
        string memory _symbol,
        uint8 _decimals
    ) payable Ownable(_contractOwner) {
        IDiamondCut.FacetCut[] memory cut = new IDiamondCut.FacetCut[](4);

        bytes4[] memory cutSelectors = new bytes4[](1);
        cutSelectors[0] = IDiamondCut.diamondCut.selector;
        cut[0] = IDiamondCut.FacetCut({
            facetAddress: _diamondCutFacet,
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: cutSelectors
        });

        bytes4[] memory loupeSelectors = new bytes4[](4);
        loupeSelectors[0] = IDiamondLoupe.facets.selector;
        loupeSelectors[1] = IDiamondLoupe.facetFunctionSelectors.selector;
        loupeSelectors[2] = IDiamondLoupe.facetAddresses.selector;
        loupeSelectors[3] = IDiamondLoupe.facetAddress.selector;
        cut[1] = IDiamondCut.FacetCut({
            facetAddress: _diamondLoupeFacet,
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: loupeSelectors
        });

        bytes4[] memory erc20Selectors = new bytes4[](12);
        erc20Selectors[0] = IERC20.balanceOf.selector;
        erc20Selectors[1] = IERC20.transfer.selector;
        erc20Selectors[2] = IERC20.allowance.selector;
        erc20Selectors[3] = IERC20.approve.selector;
        erc20Selectors[4] = IERC20.transferFrom.selector;
        erc20Selectors[5] = IERC20.totalSupply.selector;
        erc20Selectors[6] = bytes4(keccak256("name()"));
        erc20Selectors[7] = bytes4(keccak256("symbol()"));
        erc20Selectors[8] = bytes4(keccak256("decimals()"));
        erc20Selectors[9] = bytes4(keccak256("mint(uint256)"));
        erc20Selectors[10] = bytes4(keccak256("pause()"));
        erc20Selectors[11] = bytes4(keccak256("unpause()"));
        cut[2] = IDiamondCut.FacetCut({
            facetAddress: _erc20Facet,
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: erc20Selectors
        });

        bytes4[] memory adminSelectors = new bytes4[](2);
        adminSelectors[0] = bytes4(keccak256("withdraw(address,uint256)"));
        adminSelectors[1] = bytes4(keccak256("sweepETH(address)"));
        cut[3] = IDiamondCut.FacetCut({
            facetAddress: _adminFacet,
            action: IDiamondCut.FacetCutAction.Add,
            functionSelectors: adminSelectors
        });

        LibDiamond.diamondCut(cut, address(0), "");

        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        es.name = _name;
        es.symbol = _symbol;
        es.decimals = _decimals;
        uint256 scale = 10 ** uint256(_decimals);
        es.maxTotalSupply = 10_000_000 * scale;
        es.maxMintPerUser = 100 * scale;
    }

    fallback() external payable {
        LibDiamond.DiamondStorage storage ds;
        bytes32 position = LibDiamond.DIAMOND_STORAGE_POSITION;
        assembly {
            ds.slot := position
        }
        address facet = ds.selectorToFacetAndPosition[msg.sig].facetAddress;
        require(facet != address(0), "Diamond: Function does not exist");
        assembly {
            calldatacopy(0, 0, calldatasize())
            let result := delegatecall(gas(), facet, 0, calldatasize(), 0, 0)
            returndatacopy(0, 0, returndatasize())
            switch result
                case 0 { revert(0, returndatasize()) }
                default { return(0, returndatasize()) }
        }
    }

    receive() external payable {}
}

contract DiamondCutFacet is IDiamondCut, Ownable {
    constructor(address initialOwner) Ownable(initialOwner) {}

    function diamondCut(
        FacetCut[] calldata _diamondCut,
        address _init,
        bytes calldata _calldata
    ) external override onlyOwner {
        LibDiamond.diamondCut(_diamondCut, _init, _calldata);
    }
}

interface IDiamondLoupe {
    struct Facet {
        address facetAddress;
        bytes4[] functionSelectors;
    }

    function facets() external view returns (Facet[] memory facets_);
    function facetFunctionSelectors(address facet) external view returns (bytes4[] memory facetFunctionSelectors);
    function facetAddresses() external view returns (address[] memory facetAddresses_);
    function facetAddress(bytes4 functionSelector) external view returns (address facetAddress);
}

contract DiamondLoupeFacet is IDiamondLoupe {
    function facets() external view override returns (Facet[] memory facets_) {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        facets_ = new Facet[](ds.facetAddresses.length);
        for (uint256 facetIndex; facetIndex < ds.facetAddresses.length; facetIndex++) {
            address facetAddress_ = ds.facetAddresses[facetIndex];
            facets_[facetIndex].facetAddress = facetAddress_;
            facets_[facetIndex].functionSelectors = ds.facetFunctionSelectors[facetAddress_].functionSelectors;
        }
    }

    function facetFunctionSelectors(address _facet) external view override returns (bytes4[] memory facetFunctionSelectors_) {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        facetFunctionSelectors_ = ds.facetFunctionSelectors[_facet].functionSelectors;
    }

    function facetAddresses() external view override returns (address[] memory facetAddresses_) {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        facetAddresses_ = ds.facetAddresses;
    }

    function facetAddress(bytes4 _functionSelector) external view override returns (address facetAddress_) {
        LibDiamond.DiamondStorage storage ds = LibDiamond.diamondStorage();
        facetAddress_ = ds.selectorToFacetAndPosition[_functionSelector].facetAddress;
    }
}

library LibERC20Storage {
    bytes32 constant ERC20_STORAGE_POSITION = keccak256("erc20.storage");

    struct ERC20Storage {
        string name;
        string symbol;
        uint8 decimals;
        uint256 totalSupply;
        mapping(address => uint256) balances;
        mapping(address => mapping(address => uint256)) allowances;
        uint256 maxTotalSupply;
        uint256 maxMintPerUser;
        mapping(address => uint256) userMinted;
        bool paused;
        address owner;
    }

    function erc20Storage() internal pure returns (ERC20Storage storage es) {
        bytes32 position = ERC20_STORAGE_POSITION;
        assembly {
            es.slot := position
        }
    }
}

contract ERC20Facet is IERC20 {
    event Paused(address account);
    event Unpaused(address account);

    modifier whenNotPaused() {
        require(!LibERC20Storage.erc20Storage().paused, "ERC20: paused");
        _;
    }

    modifier onlyOwner() {
        require(msg.sender == LibERC20Storage.erc20Storage().owner, "ERC20: caller is not the owner");
        _;
    }

    function name() public view returns (string memory) {
        return LibERC20Storage.erc20Storage().name;
    }

    function symbol() public view returns (string memory) {
        return LibERC20Storage.erc20Storage().symbol;
    }

    function decimals() public view returns (uint8) {
        return LibERC20Storage.erc20Storage().decimals;
    }

    function totalSupply() public view override returns (uint256) {
        return LibERC20Storage.erc20Storage().totalSupply;
    }

    function balanceOf(address account) public view override returns (uint256) {
        return LibERC20Storage.erc20Storage().balances[account];
    }

    function transfer(address to, uint256 amount) public override whenNotPaused returns (bool) {
        _transfer(msg.sender, to, amount);
        return true;
    }

    function allowance(address owner, address spender) public view override returns (uint256) {
        return LibERC20Storage.erc20Storage().allowances[owner][spender];
    }

    function approve(address spender, uint256 amount) public override returns (bool) {
        _approve(msg.sender, spender, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) public override whenNotPaused returns (bool) {
        if (msg.sender != from) {
            uint256 currentAllowance = LibERC20Storage.erc20Storage().allowances[from][msg.sender];
            require(currentAllowance >= amount, "ERC20: insufficient allowance");
            _approve(from, msg.sender, currentAllowance - amount);
        }
        _transfer(from, to, amount);
        return true;
    }

    function _transfer(address from, address to, uint256 amount) internal {
        require(from != address(0), "ERC20: transfer from the zero address");
        require(to != address(0), "ERC20: transfer to the zero address");
        
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        require(es.balances[from] >= amount, "ERC20: transfer amount exceeds balance");
        
        es.balances[from] -= amount;
        es.balances[to] += amount;
        
        emit Transfer(from, to, amount);
    }

    function _approve(address owner, address spender, uint256 amount) internal {
        require(owner != address(0), "ERC20: approve from the zero address");
        require(spender != address(0), "ERC20: approve to the zero address");
        
        LibERC20Storage.erc20Storage().allowances[owner][spender] = amount;
        emit Approval(owner, spender, amount);
    }

    function _mint(address account, uint256 amount) internal {
        require(account != address(0), "ERC20: mint to the zero address");
        
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        es.totalSupply += amount;
        es.balances[account] += amount;
        
        emit Transfer(address(0), account, amount);
    }

    function mint(uint256 amount) public whenNotPaused {
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        require(amount > 0, "ERC20: mint amount must be > 0");
        uint256 newUserMinted = es.userMinted[msg.sender] + amount;
        require(newUserMinted <= es.maxMintPerUser, "ERC20: exceeds per-user mint limit");
        require(es.totalSupply + amount <= es.maxTotalSupply, "ERC20: exceeds total supply cap");
        es.userMinted[msg.sender] = newUserMinted;
        _mint(msg.sender, amount);
    }

    function pause() external onlyOwner {
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        require(!es.paused, "ERC20: already paused");
        es.paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyOwner {
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        require(es.paused, "ERC20: not paused");
        es.paused = false;
        emit Unpaused(msg.sender);
    }
}

contract AdminFacet is Ownable {
    constructor(address initialOwner) Ownable(initialOwner) {}

    function withdraw(address to, uint256 amount) external onlyOwner {
        LibERC20Storage.ERC20Storage storage es = LibERC20Storage.erc20Storage();
        require(es.balances[address(this)] >= amount, "Admin: insufficient balance");
        es.balances[address(this)] -= amount;
        es.balances[to] += amount;
        emit IERC20.Transfer(address(this), to, amount);
    }

    function sweepETH(address to) external onlyOwner {
        require(to != address(0), "Admin: cannot sweep to zero address");
        uint256 balance = address(this).balance;
        (bool sent, ) = to.call{value: balance}("");
        require(sent, "Admin: ETH transfer failed");
    }
}