#pragma once
#include <string>

namespace IDE_AI {

class AICoreHybrid {
public:
    AICoreHybrid();
    ~AICoreHybrid();
    
    void initialize_model(const std::string& model_path);
    void train_model(const std::string& predicted, const std::string& actual);
    float predict_performance(const std::string& code_snippet);
    std::string analyze_intent(const std::string& user_intent);
    
private:
    bool model_loaded_;
    std::string current_model_;
};

} // namespace IDE_AI
