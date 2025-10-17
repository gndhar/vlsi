#include <iostream>
#include <fstream>
#include <vector>
#include <string>
#include <sstream>
#include <algorithm>
#include <iomanip>
#include <filesystem>
#include <cstring>
#include <cstdint>

class ViterbiDecoder {
private:
    uint32_t N, M;
    std::vector<std::vector<float>> A_data;
    std::vector<std::vector<float>> B_data;
    std::string testcase;
    std::string files_path;

    // Helper function to convert hex string to float (big-endian)
    float hexToFloat(const std::string& hex_str) {
        uint32_t hex_val = std::stoul(hex_str, nullptr, 16);
        // Convert from big-endian to host byte order
        uint32_t be_val = __builtin_bswap32(hex_val);
        float result;
        std::memcpy(&result, &be_val, sizeof(float));
        return result;
    }

    // Helper function to convert float to hex string (big-endian)
    std::string floatToHex(float value) {
        uint32_t int_val;
        std::memcpy(&int_val, &value, sizeof(float));
        // Convert to big-endian
        uint32_t be_val = __builtin_bswap32(int_val);
        
        std::stringstream ss;
        ss << std::hex << std::setfill('0') << std::setw(8) << be_val;
        return ss.str();
    }

    // Find file with specific prefix and suffix
    std::string findFile(const std::string& prefix, const std::string& suffix) {
        for (const auto& entry : std::filesystem::directory_iterator(files_path)) {
            std::string filename = entry.path().filename().string();
            if (filename.substr(0, prefix.length()) == prefix && 
                filename.substr(filename.length() - suffix.length()) == suffix) {
                return filename;
            }
        }
        throw std::runtime_error("File not found with prefix: " + prefix + " and suffix: " + suffix);
    }

    void readParameters() {
        // Find and read N, M from N_*.dat file
        std::string n_file = findFile("N_", ".dat");
        std::ifstream n_stream(files_path + n_file);
        if (!n_stream.is_open()) {
            throw std::runtime_error("Cannot open file: " + n_file);
        }
        
        std::string line;
        std::getline(n_stream, line);
        N = static_cast<uint32_t>(std::stoul(line, nullptr, 16));
        std::getline(n_stream, line);
        M = static_cast<uint32_t>(std::stoul(line, nullptr, 16));
        n_stream.close();

        std::cout << "N = " << N << ", M = " << M << std::endl;

        // Read A matrix from A_*.dat file
        std::string a_file = findFile("A_", ".dat");
        std::ifstream a_stream(files_path + a_file);
        if (!a_stream.is_open()) {
            throw std::runtime_error("Cannot open file: " + a_file);
        }

        A_data.resize(N + 1, std::vector<float>(N, 0.0f));
        for (uint32_t i = 0; i < N + 1; i++) {
            for (uint32_t j = 0; j < N; j++) {
                std::getline(a_stream, line);
                A_data[i][j] = hexToFloat(line);
            }
        }
        a_stream.close();

        // Read B matrix from B_*.dat file
        std::string b_file = findFile("B_", ".dat");
        std::ifstream b_stream(files_path + b_file);
        if (!b_stream.is_open()) {
            throw std::runtime_error("Cannot open file: " + b_file);
        }

        B_data.resize(N, std::vector<float>(M, 0.0f));
        for (uint32_t i = 0; i < N; i++) {
            for (uint32_t j = 0; j < M; j++) {
                std::getline(b_stream, line);
                B_data[i][j] = hexToFloat(line);
            }
        }
        b_stream.close();
    }

    std::vector<std::vector<uint32_t>> readInputs() {
        std::string input_file = findFile("input_", ".dat");
        std::ifstream input_stream(files_path + input_file);
        if (!input_stream.is_open()) {
            throw std::runtime_error("Cannot open file: " + input_file);
        }

        std::vector<std::vector<uint32_t>> inputs;
        std::vector<uint32_t> curr;
        std::string line;

        while (std::getline(input_stream, line)) {
            if (static_cast<uint32_t>(std::stoul(line, nullptr, 16)) == 0 && curr.empty()) {
                break;
            }
            if (line == "FFFFFFFF") {
                inputs.push_back(curr);
                curr.clear();
            } else {
                curr.push_back(static_cast<uint32_t>(std::stoul(line, nullptr, 16)));
            }
        }
        input_stream.close();
        return inputs;
    }

    void processSequence(const std::vector<uint32_t>& input) {
        uint32_t T = static_cast<uint32_t>(input.size());
        
        // Initialize Viterbi tables
        std::vector<std::vector<float>> V_states(T, std::vector<float>(N, 0.0f));
        std::vector<std::vector<uint32_t>> backtrack(T, std::vector<uint32_t>(N, 0));
        std::vector<uint32_t> path(T);

        // Initialize first time step (t = 0)
        for (uint32_t j = 0; j < N; j++) {
            V_states[0][j] = A_data[0][j] + B_data[j][input[0] - 1];
        }

        // Forward pass (t > 0)
        for (uint32_t t = 1; t < T; t++) {
            for (uint32_t j = 0; j < N; j++) {
                float max_val = -std::numeric_limits<float>::infinity();
                uint32_t max_idx = 0;
                
                for (uint32_t i = 0; i < N; i++) {
                    float score = V_states[t-1][i] + A_data[i+1][j];
                    if (score > max_val) {
                        max_val = score;
                        max_idx = i;
                    }
                }
                
                V_states[t][j] = max_val + B_data[j][input[t] - 1];
                backtrack[t][j] = max_idx + 1;  // 1-indexed
            }
        }

        // Find best final state
        float v_prob = -std::numeric_limits<float>::infinity();
        uint32_t best_final_state = 0;
        for (uint32_t j = 0; j < N; j++) {
            if (V_states[T-1][j] > v_prob) {
                v_prob = V_states[T-1][j];
                best_final_state = j;
            }
        }

        // Backward pass to reconstruct path
        path[T-1] = best_final_state + 1;  // 1-indexed
        for (uint32_t t = T - 1; t > 0; t--) {
            path[t-1] = backtrack[t][path[t] - 1];  // Convert to 0-indexed for backtrack lookup
        }

        // Output results
        for (uint32_t state : path) {
            std::cout << std::hex << state << std::endl;
        }
        std::cout << floatToHex(v_prob) << std::endl;
    }

public:
    ViterbiDecoder(const std::string& test_case) : testcase(test_case) {
        files_path = "./test-cases/" + testcase + "/";
    }

    void run() {
        try {
            readParameters();
            auto inputs = readInputs();
            
            for (const auto& input : inputs) {
                for (auto i : input) std::cout << i << '\n';
                processSequence(input);
            }
        } catch (const std::exception& e) {
            std::cerr << "Error: " << e.what() << std::endl;
        }
    }
};

int main() {
    std::string testcase = "small";
    ViterbiDecoder decoder(testcase);
    decoder.run();
    
    return 0;
}
