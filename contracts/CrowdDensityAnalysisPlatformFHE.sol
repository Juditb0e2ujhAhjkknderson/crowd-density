// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import { FHE, euint32, ebool } from "@fhevm/solidity/lib/FHE.sol";
import { SepoliaConfig } from "@fhevm/solidity/config/ZamaConfig.sol";

contract CrowdDensityAnalysisPlatformFHE is SepoliaConfig {
    // Structure to store encrypted report data
    struct EncryptedReport {
        uint256 id;
        euint32 encryptedTitle;   // Encrypted report title
        euint32 encryptedContent; // Encrypted report content
        euint32 encryptedCategory; // Encrypted report category
        uint256 timestamp;
    }
    
    // Structure to store decrypted report data
    struct DecryptedReport {
        string title;
        string content;
        string category;
        bool isRevealed; // Tracks if the report has been decrypted
    }

    // Contract state variables
    uint256 public reportCount; // Tracks the total number of reports
    mapping(uint256 => EncryptedReport) public encryptedReports; // Mapping to store encrypted reports
    mapping(uint256 => DecryptedReport) public decryptedReports; // Mapping to store decrypted reports
    
    // Encrypted category counters
    mapping(string => euint32) private encryptedCategoryCount; // Encrypted category count
    string[] private categoryList; // List of categories

    // Mapping to track decryption requests
    mapping(uint256 => uint256) private requestToReportId;
    
    // Events
    event ReportSubmitted(uint256 indexed id, uint256 timestamp); // Emitted when a report is submitted
    event DecryptionRequested(uint256 indexed id); // Emitted when a decryption request is made
    event ReportDecrypted(uint256 indexed id); // Emitted when a report is decrypted
    
    // Modifier to ensure only the original reporter can decrypt the report
    modifier onlyReporter(uint256 reportId) {
        // Access control logic can be added in real-world implementation
        _; 
    }
    
    /// @notice Submit an encrypted report to the platform
    function submitEncryptedReport(
        euint32 encryptedTitle,
        euint32 encryptedContent,
        euint32 encryptedCategory
    ) public {
        reportCount += 1;
        uint256 newId = reportCount;
        
        encryptedReports[newId] = EncryptedReport({
            id: newId,
            encryptedTitle: encryptedTitle,
            encryptedContent: encryptedContent,
            encryptedCategory: encryptedCategory,
            timestamp: block.timestamp
        });
        
        // Initialize decrypted state for the new report
        decryptedReports[newId] = DecryptedReport({
            title: "",
            content: "",
            category: "",
            isRevealed: false
        });
        
        emit ReportSubmitted(newId, block.timestamp); // Emit report submitted event
    }
    
    /// @notice Request decryption of an encrypted report
    function requestReportDecryption(uint256 reportId) public onlyReporter(reportId) {
        EncryptedReport storage report = encryptedReports[reportId];
        require(!decryptedReports[reportId].isRevealed, "Report already decrypted");
        
        // Prepare encrypted data for decryption
        bytes32 ;
        ciphertexts[0] = FHE.toBytes32(report.encryptedTitle);
        ciphertexts[1] = FHE.toBytes32(report.encryptedContent);
        ciphertexts[2] = FHE.toBytes32(report.encryptedCategory);
        
        // Request decryption and store the request ID
        uint256 reqId = FHE.requestDecryption(ciphertexts, this.decryptReport.selector);
        requestToReportId[reqId] = reportId;
        
        emit DecryptionRequested(reportId); // Emit decryption requested event
    }
    
    /// @notice Callback function to receive decrypted report data
    function decryptReport(
        uint256 requestId,
        bytes memory cleartexts,
        bytes memory proof
    ) public {
        uint256 reportId = requestToReportId[requestId];
        require(reportId != 0, "Invalid request");
        
        EncryptedReport storage eReport = encryptedReports[reportId];
        DecryptedReport storage dReport = decryptedReports[reportId];
        require(!dReport.isRevealed, "Report already decrypted");
        
        // Verify the decryption proof
        FHE.checkSignatures(requestId, cleartexts, proof);
        
        // Decode the decrypted data
        string[] memory results = abi.decode(cleartexts, (string[]));
        
        // Assign decrypted values to the report
        dReport.title = results[0];
        dReport.content = results[1];
        dReport.category = results[2];
        dReport.isRevealed = true;
        
        // Update category count
        if (FHE.isInitialized(encryptedCategoryCount[dReport.category]) == false) {
            encryptedCategoryCount[dReport.category] = FHE.asEuint32(0);
            categoryList.push(dReport.category);
        }
        encryptedCategoryCount[dReport.category] = FHE.add(
            encryptedCategoryCount[dReport.category], 
            FHE.asEuint32(1)
        );
        
        emit ReportDecrypted(reportId); // Emit report decrypted event
    }
    
    /// @notice Retrieve the decrypted report data
    function getDecryptedReport(uint256 reportId) public view returns (
        string memory title,
        string memory content,
        string memory category,
        bool isRevealed
    ) {
        DecryptedReport storage r = decryptedReports[reportId];
        return (r.title, r.content, r.category, r.isRevealed); // Return decrypted report details
    }
    
    /// @notice Retrieve the encrypted category count
    function getEncryptedCategoryCount(string memory category) public view returns (euint32) {
        return encryptedCategoryCount[category]; // Return the count of encrypted reports for a category
    }
    
    /// @notice Request the decryption of a category count
    function requestCategoryCountDecryption(string memory category) public {
        euint32 count = encryptedCategoryCount[category];
        require(FHE.isInitialized(count), "Category not found");
        
        bytes32 ;
        ciphertexts[0] = FHE.toBytes32(count);
        
        uint256 reqId = FHE.requestDecryption(ciphertexts, this.decryptCategoryCount.selector);
        requestToReportId[reqId] = bytes32ToUint(keccak256(abi.encodePacked(category)));
    }
    
    /// @notice Callback function for the decrypted category count
    function decryptCategoryCount(
        uint256 requestId,
        bytes memory cleartexts,
        bytes memory proof
    ) public {
        uint256 categoryHash = requestToReportId[requestId];
        string memory category = getCategoryFromHash(categoryHash);
        
        // Verify decryption proof
        FHE.checkSignatures(requestId, cleartexts, proof);
        
        // Decode the decrypted category count
        uint32 count = abi.decode(cleartexts, (uint32));
        // Handle decrypted count (can be emitted or stored as needed)
    }
    
    // Helper function to convert bytes32 to uint256
    function bytes32ToUint(bytes32 b) private pure returns (uint256) {
        return uint256(b);
    }
    
    // Helper function to retrieve category name from hash
    function getCategoryFromHash(uint256 hash) private view returns (string memory) {
        for (uint i = 0; i < categoryList.length; i++) {
            if (bytes32ToUint(keccak256(abi.encodePacked(categoryList[i]))) == hash) {
                return categoryList[i];
            }
        }
        revert("Category not found");
    }
}
